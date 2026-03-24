#!/usr/bin/env python3
"""
Gaming Leads Discovery Pipeline

Usage:
  gaming_leads.py run          # Full pipeline: discover, score, report
  gaming_leads.py status <id> [set <field> <value>]
  gaming_leads.py cleanup      # Delete stale leads (new > 30 days)
"""

import os
import re
import json
import sqlite3
import logging
from datetime import datetime, timedelta, timezone
from pathlib import Path

import googleapiclient.discovery
import googleapiclient.errors
from openai import OpenAI
from dotenv import load_dotenv

# Load environment
load_dotenv()
workspace = Path(__file__).resolve().parent.parent

# Load global OpenClaw secrets first, then workspace override (if present)
global_secrets_env = workspace.parent / "secrets.env"  # ~/.openclaw/secrets.env
if global_secrets_env.exists():
    load_dotenv(dotenv_path=global_secrets_env, override=False)

workspace_secrets_env = workspace / "secrets.env"  # ~/.openclaw/workspace/secrets.env
if workspace_secrets_env.exists():
    load_dotenv(dotenv_path=workspace_secrets_env, override=True)

# Configuration
YOUTUBE_API_KEY = os.getenv("YOUTUBE_API_KEY")
OPENROUTER_API_KEY = os.getenv("OPENROUTER_API_KEY")
AI_MODEL = os.getenv("AI_MODEL", "stepfun/step-3.5-flash:free")

# Lead filters (override via env when needed)
MIN_SUBS = int(os.getenv("GL_MIN_SUBS", "10000"))
MAX_SUBS = int(os.getenv("GL_MAX_SUBS", "200000"))
MAX_SHORTS_PCT = float(os.getenv("GL_MAX_SHORTS_PCT", "25"))
MIN_CHANNEL_TOTAL_VIEWS = int(os.getenv("GL_MIN_TOTAL_VIEWS", "100000"))
MIN_VIDEO_COUNT = int(os.getenv("GL_MIN_VIDEO_COUNT", "20"))
MAX_DAYS_SINCE_UPLOAD = int(os.getenv("GL_MAX_DAYS_SINCE_UPLOAD", "14"))
MIN_VIEWS_90D_EST = int(os.getenv("GL_MIN_VIEWS_90D_EST", "150000"))
MIN_AVG_VIEWS_RECENT = int(os.getenv("GL_MIN_AVG_VIEWS_RECENT", "5000"))
DISCOVERY_QUERIES = [q.strip() for q in os.getenv(
    "GL_DISCOVERY_QUERIES",
    "minecraft,roblox,cs2,counter strike 2,rainbow 6 siege,r6 siege"
).split(",") if q.strip()]
DISCOVERY_REGION = os.getenv("GL_DISCOVERY_REGION", "US")
DISCOVERY_MAX_PER_QUERY = int(os.getenv("GL_DISCOVERY_MAX_PER_QUERY", "50"))
REQUIRE_US_EN = os.getenv("GL_REQUIRE_US_EN", "0") in ("1", "true", "yes", "on")

DATA_DIR = workspace / "data" / "gaming_leads"
LOGS_DIR = workspace / "logs"
DB_PATH = DATA_DIR / "gaming_leads.db"
LOG_PATH = LOGS_DIR / "gaming_leads.log"

# Ensure directories
DATA_DIR.mkdir(parents=True, exist_ok=True)
LOGS_DIR.mkdir(exist_ok=True)

# Logging
logging.basicConfig(
    filename=LOG_PATH,
    level=logging.INFO,
    format="%(asctime)s %(levelname)s: %(message)s"
)
logger = logging.getLogger("gaming-leads")

def get_youtube():
    if not YOUTUBE_API_KEY:
        raise ValueError("YOUTUBE_API_KEY not set")
    return googleapiclient.discovery.build(
        "youtube", "v3", developerKey=YOUTUBE_API_KEY, cache_discovery=False
    )

def init_db():
    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()
    cur.execute("""
    CREATE TABLE IF NOT EXISTS gaming_leads (
        channelId TEXT PRIMARY KEY,
        channelTitle TEXT,
        subscriberCount INTEGER,
        shortsPercentage REAL,
        estimatedRecentViews INTEGER,
        contactSnippet TEXT,
        contactLikelihood REAL DEFAULT 0,
        contactFound BOOLEAN DEFAULT 0,
        businessReady BOOLEAN DEFAULT 0,
        views90dEst INTEGER DEFAULT 0,
        country TEXT,
        defaultLanguage TEXT,
        recentUpload BOOLEAN DEFAULT 0,
        lastUploadAt TEXT,
        lastLongFormUploadAt TEXT,
        lastShortUploadAt TEXT,
        score INTEGER,
        reason TEXT,
        outreachSubject TEXT,
        outreachDraft TEXT,
        status TEXT DEFAULT 'new',
        contacted BOOLEAN DEFAULT 0,
        started_work BOOLEAN DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )
    """)

    # Lightweight migrations for existing DBs
    cur.execute("PRAGMA table_info(gaming_leads)")
    existing_cols = {r[1] for r in cur.fetchall()}
    if 'contactLikelihood' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN contactLikelihood REAL DEFAULT 0")
    if 'businessReady' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN businessReady BOOLEAN DEFAULT 0")
    if 'views90dEst' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN views90dEst INTEGER DEFAULT 0")
    if 'country' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN country TEXT")
    if 'defaultLanguage' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN defaultLanguage TEXT")
    if 'recentUpload' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN recentUpload BOOLEAN DEFAULT 0")
    if 'lastUploadAt' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN lastUploadAt TEXT")
    if 'lastLongFormUploadAt' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN lastLongFormUploadAt TEXT")
    if 'lastShortUploadAt' not in existing_cols:
        cur.execute("ALTER TABLE gaming_leads ADD COLUMN lastShortUploadAt TEXT")

    # Skip-list for hard rejects
    cur.execute("""
    CREATE TABLE IF NOT EXISTS skip_channels (
        channelId TEXT PRIMARY KEY,
        reason TEXT,
        last_seen TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )
    """)

    # Cooldown tracking for surfaced leads in morning brief
    cur.execute("""
    CREATE TABLE IF NOT EXISTS presented_channels (
        channelId TEXT PRIMARY KEY,
        lastPresentedAt TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )
    """)

    conn.commit()
    conn.close()

def get_connection():
    return sqlite3.connect(DB_PATH)

def iso_timestamp():
    return datetime.utcnow().isoformat(sep=' ', timespec='seconds')

def insert_channel(conn, data):
    cur = conn.cursor()
    fields = list(data.keys())
    placeholders = ','.join(['?']*len(fields))
    sql = f"INSERT OR IGNORE INTO gaming_leads ({', '.join(fields)}) VALUES ({placeholders})"
    cur.execute(sql, list(data.values()))
    if cur.rowcount > 0:
        logger.info(f"Inserted new channel: {data['channelId']}")
    conn.commit()
    return cur.rowcount

def update_lead(conn, channel_id, updates):
    if not updates:
        return
    cur = conn.cursor()
    set_clause = ', '.join([f"{k} = ?" for k in updates.keys()])
    values = list(updates.values()) + [iso_timestamp(), channel_id]
    cur.execute(f"UPDATE gaming_leads SET {set_clause}, last_updated = ? WHERE channelId = ?", values)
    conn.commit()

def select_leads_to_score(conn):
    cur = conn.cursor()
    cutoff = (datetime.utcnow() - timedelta(days=30)).isoformat(sep=' ', timespec='seconds')
    cur.execute("""
    SELECT * FROM gaming_leads
    WHERE (status = 'new' OR (status = 'scored' AND last_updated < ?))
      AND contacted = 0 AND started_work = 0
    """, (cutoff,))
    rows = cur.fetchall()
    cols = [desc[0] for desc in cur.description]
    return [dict(zip(cols, row)) for row in rows]

def is_skipped(conn, channel_id):
    cur = conn.cursor()
    cur.execute("SELECT 1 FROM skip_channels WHERE channelId = ?", (channel_id,))
    return cur.fetchone() is not None

def add_skip(conn, channel_id, reason):
    cur = conn.cursor()
    cur.execute(
        """INSERT INTO skip_channels (channelId, reason, last_seen)
           VALUES (?, ?, CURRENT_TIMESTAMP)
           ON CONFLICT(channelId) DO UPDATE SET
             reason=excluded.reason,
             last_seen=CURRENT_TIMESTAMP""",
        (channel_id, reason[:200])
    )
    conn.commit()

def fetch_channel_stats(youtube, channel_id):
    resp = youtube.channels().list(
        part="snippet,statistics,brandingSettings",
        id=channel_id
    ).execute()
    if not resp['items']:
        return None
    ch = resp['items'][0]
    branding = ch.get('brandingSettings', {}).get('channel', {})
    return {
        'channelTitle': ch['snippet']['title'],
        'subscriberCount': int(ch['statistics'].get('subscriberCount', 0)),
        'totalViewCount': int(ch['statistics'].get('viewCount', 0)),
        'videoCount': int(ch['statistics'].get('videoCount', 0)),
        'description': ch['snippet'].get('description', ''),
        'customUrl': ch['snippet'].get('customUrl', ''),
        'country': ch['snippet'].get('country') or branding.get('country') or '',
        'defaultLanguage': branding.get('defaultLanguage') or '',
        'defaultAudioLanguage': branding.get('defaultAudioLanguage') or ''
    }

def fetch_uploads_playlist_id(youtube, channel_id):
    resp = youtube.channels().list(
        part="contentDetails",
        id=channel_id
    ).execute()
    if not resp['items']:
        return None
    return resp['items'][0]['contentDetails']['relatedPlaylists']['uploads']

def fetch_recent_videos(youtube, playlist_id, max_results=20):
    videos = []
    next_page = None
    while len(videos) < max_results:
        req = youtube.playlistItems().list(
            part="contentDetails,snippet",
            playlistId=playlist_id,
            maxResults=min(50, max_results - len(videos)),
            pageToken=next_page
        ) if next_page else youtube.playlistItems().list(
            part="contentDetails,snippet",
            playlistId=playlist_id,
            maxResults=min(50, max_results - len(videos))
        )
        resp = req.execute()
        for item in resp['items']:
            videos.append({
                'videoId': item['contentDetails']['videoId'],
                'publishedAt': item.get('contentDetails', {}).get('videoPublishedAt') or item.get('snippet', {}).get('publishedAt')
            })
        next_page = resp.get('nextPageToken')
        if not next_page or len(videos) >= max_results:
            break
    return videos[:max_results]

def fetch_videos_details(youtube, video_ids):
    if not video_ids:
        return []
    videos = []
    for i in range(0, len(video_ids), 50):
        chunk = video_ids[i:i+50]
        resp = youtube.videos().list(
            part="contentDetails,statistics",
            id=','.join(chunk)
        ).execute()
        for item in resp['items']:
            dur = item['contentDetails']['duration']
            m = re.search(r'PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?', dur)
            if not m:
                h = m_ = s = 0
            else:
                h, m_, s = map(lambda x: int(x) if x else 0, m.groups())
            secs = h*3600 + m_*60 + s
            view_count = int(item['statistics'].get('viewCount', 0))
            videos.append({
                'videoId': item.get('id'),
                'duration': secs,
                'views': view_count
            })
    return videos

def compute_shorts_percentage(videos):
    if not videos:
        return 0.0
    shorts = sum(1 for v in videos if v['duration'] < 60)
    return (shorts / len(videos)) * 100

def total_estimated_views(videos):
    return sum(v['views'] for v in videos)

def estimate_views_last_n_days(recent_video_items, videos, n_days=90):
    cutoff = datetime.now(timezone.utc) - timedelta(days=n_days)
    views_by_id = {v.get('videoId'): int(v.get('views', 0)) for v in videos}
    total = 0
    for item in recent_video_items:
        vid = item.get('videoId')
        published = item.get('publishedAt')
        if not vid or not published:
            continue
        try:
            dt = datetime.fromisoformat(published.replace('Z', '+00:00'))
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=timezone.utc)
        except Exception:
            continue
        if dt >= cutoff:
            total += views_by_id.get(vid, 0)
    return total

def latest_upload_iso(recent_video_items):
    stamps = [v.get('publishedAt') for v in recent_video_items if v.get('publishedAt')]
    if not stamps:
        return None
    return max(stamps)


def latest_upload_by_type(recent_video_items, videos, is_short=True):
    """Return latest publishedAt for shorts (<60s) or long-form (>=60s)."""
    if not recent_video_items or not videos:
        return None
    duration_by_id = {v.get('videoId'): int(v.get('duration', 0) or 0) for v in videos}
    stamps = []
    for item in recent_video_items:
        vid = item.get('videoId')
        published = item.get('publishedAt')
        if not vid or not published:
            continue
        duration = duration_by_id.get(vid)
        if duration is None:
            continue
        if is_short and duration < 60:
            stamps.append(published)
        if (not is_short) and duration >= 60:
            stamps.append(published)
    if not stamps:
        return None
    return max(stamps)

def is_recent_upload(latest_iso, max_days=14):
    if not latest_iso:
        return False
    try:
        dt = datetime.fromisoformat(latest_iso.replace('Z', '+00:00'))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        age = datetime.now(timezone.utc) - dt
        return age <= timedelta(days=max_days)
    except Exception:
        return False

def extract_contact_info(description):
    snippet = description[:500] if description else ""
    text = (description or "").lower()
    emails = re.findall(r'[\w\.-]+@[\w\.-]+\.\w+', description or "")
    keywords = ['business', 'contact', 'collab', 'email', 'inquiries', 'sponsor']
    business_markers = ['business inquiry', 'business inquiries', 'for business', 'sponsorship', 'collab']

    hit_count = sum(1 for k in keywords if k in text)
    marker_count = sum(1 for k in business_markers if k in text)

    # Soft signal: estimate likelihood that outreach contact exists.
    likelihood = 0.0
    if emails:
        likelihood += 0.65
    likelihood += min(0.2, 0.05 * hit_count)
    likelihood += min(0.15, 0.05 * marker_count)
    likelihood = round(min(1.0, likelihood), 2)

    found = likelihood >= 0.35
    business_ready = likelihood >= 0.6
    return snippet, likelihood, bool(found), bool(business_ready)

def is_us_english_channel(stats):
    if not REQUIRE_US_EN:
        return True
    country = (stats.get('country') or '').upper()
    lang = (stats.get('defaultLanguage') or stats.get('defaultAudioLanguage') or '').lower()
    if country != 'US':
        return False
    if not lang.startswith('en'):
        return False
    return True

def search_gaming_channels(youtube, queries=None, per_query=50, region="US"):
    queries = queries or ["gaming"]
    channel_ids = []
    seen = set()

    for q in queries:
        next_page = None
        fetched = 0
        while fetched < per_query:
            req = youtube.search().list(
                part="snippet",
                q=q,
                type="channel",
                maxResults=min(50, per_query - fetched),
                regionCode=region,
                relevanceLanguage="en",
                order="relevance",
                pageToken=next_page
            ) if next_page else youtube.search().list(
                part="snippet",
                q=q,
                type="channel",
                maxResults=min(50, per_query - fetched),
                regionCode=region,
                relevanceLanguage="en",
                order="relevance"
            )
            resp = req.execute()
            items = resp.get('items', [])
            fetched += len(items)
            for item in items:
                cid = item['snippet']['channelId']
                if cid not in seen:
                    seen.add(cid)
                    channel_ids.append(cid)
            next_page = resp.get('nextPageToken')
            if not next_page:
                break

    return channel_ids

def run_pipeline():
    init_db()
    conn = get_connection()
    youtube = get_youtube()
    
    logger.info("Starting discovery run")
    discovered_ids = search_gaming_channels(
        youtube,
        queries=DISCOVERY_QUERIES,
        per_query=DISCOVERY_MAX_PER_QUERY,
        region=DISCOVERY_REGION
    )
    logger.info(f"Discovered {len(discovered_ids)} channels from {len(DISCOVERY_QUERIES)} queries")
    
    new_count = 0
    for ch_id in discovered_ids:
        try:
            if is_skipped(conn, ch_id):
                continue

            stats = fetch_channel_stats(youtube, ch_id)
            if not stats:
                add_skip(conn, ch_id, 'missing_stats')
                continue
            if not is_us_english_channel(stats):
                add_skip(conn, ch_id, 'not_us_or_english')
                continue
            subs = stats['subscriberCount']
            if subs < MIN_SUBS or subs > MAX_SUBS:
                add_skip(conn, ch_id, 'subscriber_range')
                continue
            if stats['totalViewCount'] < MIN_CHANNEL_TOTAL_VIEWS:
                add_skip(conn, ch_id, 'low_total_views')
                continue
            if stats['videoCount'] < MIN_VIDEO_COUNT:
                add_skip(conn, ch_id, 'low_video_count')
                continue
            playlist_id = fetch_uploads_playlist_id(youtube, ch_id)
            if not playlist_id:
                add_skip(conn, ch_id, 'no_uploads_playlist')
                continue
            recent_video_items = fetch_recent_videos(youtube, playlist_id, max_results=50)
            latest_upload_at = latest_upload_iso(recent_video_items)
            recent_ok = is_recent_upload(latest_upload_at, max_days=MAX_DAYS_SINCE_UPLOAD)
            if not recent_ok:
                add_skip(conn, ch_id, 'not_recent_uploader')
                continue

            video_ids = [v['videoId'] for v in recent_video_items if v.get('videoId')]
            videos = fetch_videos_details(youtube, video_ids)
            shorts_pct = compute_shorts_percentage(videos)
            if shorts_pct > MAX_SHORTS_PCT:
                add_skip(conn, ch_id, 'too_many_shorts')
                continue
            est_views = total_estimated_views(videos)
            views_90d_est = estimate_views_last_n_days(recent_video_items, videos, n_days=90)
            avg_recent_views = (est_views // len(videos)) if videos else 0
            last_longform_upload_at = latest_upload_by_type(recent_video_items, videos, is_short=False)
            last_short_upload_at = latest_upload_by_type(recent_video_items, videos, is_short=True)
            if views_90d_est < MIN_VIEWS_90D_EST or avg_recent_views < MIN_AVG_VIEWS_RECENT:
                add_skip(conn, ch_id, 'low_recent_performance')
                continue

            contact_snippet, contact_likelihood, contact_found, business_ready = extract_contact_info(stats['description'])

            data = {
                'channelId': ch_id,
                'channelTitle': stats['channelTitle'],
                'subscriberCount': subs,
                'shortsPercentage': round(shorts_pct, 2),
                'estimatedRecentViews': est_views,
                'views90dEst': views_90d_est,
                'contactSnippet': contact_snippet[:500],
                'contactLikelihood': contact_likelihood,
                'contactFound': int(contact_found),
                'businessReady': int(business_ready),
                'country': stats.get('country', ''),
                'defaultLanguage': (stats.get('defaultLanguage') or stats.get('defaultAudioLanguage') or ''),
                'recentUpload': int(recent_ok),
                'lastUploadAt': latest_upload_at,
                'lastLongFormUploadAt': last_longform_upload_at,
                'lastShortUploadAt': last_short_upload_at,
                'status': 'new'
            }
            inserted = insert_channel(conn, data)
            new_count += inserted
        except Exception as e:
            logger.error(f"Error processing channel {ch_id}: {e}")
    conn.close()
    logger.info(f"Inserted {new_count} new channels")

    scored_count = score_leads()
    logger.info(f"Scored {scored_count} leads")

    report_path = write_report()
    logger.info(f"Report written: {report_path}")

    return {"inserted": new_count, "scored": scored_count, "report": str(report_path) if report_path else None}

def score_leads(batch_size=5):
    conn = get_connection()
    leads = select_leads_to_score(conn)
    if not leads:
        conn.close()
        return 0
    total_scored = 0
    for i in range(0, len(leads), batch_size):
        batch = leads[i:i+batch_size]
        try:
            scores = ai_score_batch(batch)
        except Exception as e:
            logger.error(f"AI scoring batch error: {e}")
            continue
        for lead, result in zip(batch, scores):
            updates = {
                'score': result['score'],
                'reason': result['reason'],
                'outreachSubject': result['outreachSubject'],
                'outreachDraft': result['outreachDraft'],
                'status': 'scored'
            }
            update_lead(conn, lead['channelId'], updates)
            total_scored += 1
    conn.close()
    return total_scored

def heuristic_score_batch(leads):
    """Fallback scoring when model output is unavailable."""
    out = []
    for l in leads:
        score = 0
        reasons = []

        subs = int(l.get('subscriberCount') or 0)
        views = int(l.get('estimatedRecentViews') or 0)
        shorts = float(l.get('shortsPercentage') or 0)
        contact = bool(l.get('contactFound')) or ('@' in (l.get('contactSnippet') or ''))

        if subs >= 1000:
            score += 2
            reasons.append('monetized-size subscriber base')
        if subs >= 5000:
            score += 1
        if views >= 500000:
            score += 3
            reasons.append('strong recent view velocity')
        elif views >= 100000:
            score += 2
            reasons.append('decent recent view velocity')
        if shorts <= MAX_SHORTS_PCT:
            score += 2
            reasons.append('low Shorts reliance')
        if contact:
            score += 2
            reasons.append('contact signal present')

        score = max(0, min(10, score))
        out.append({
            'score': score,
            'reason': '; '.join(reasons) if reasons else 'gaming channel fit, needs manual review',
            'outreachSubject': f"Quick idea to repurpose {l.get('channelTitle', 'your channel')} clips",
            'outreachDraft': "Love your channel’s content direction. We can turn your long-form gaming videos into high-performing short clips with minimal lift from your team. If helpful, I can share a quick sample plan tailored to your recent uploads."
        })
    return out


def ai_score_batch(leads):
    # Determine provider from AI_MODEL prefix
    model = AI_MODEL
    if model.startswith("or/"):
        # OpenRouter provider
        api_key = os.getenv("OPENROUTER_API_KEY")
        if not api_key:
            raise ValueError("OPENROUTER_API_KEY not set")
        client = OpenAI(base_url="https://openrouter.ai/api/v1", api_key=api_key)
        model_id = model[3:]  # strip 'or/'
    elif model.startswith("openai-codex/"):
        # OpenAI provider (Codex)
        api_key = os.getenv("OPENAI_API_KEY")
        if not api_key:
            raise ValueError("OPENAI_API_KEY not set")
        client = OpenAI(api_key=api_key)
        model_id = model[13:]  # strip 'openai-codex/'
    else:
        raise ValueError(f"Unsupported model provider in AI_MODEL: {model}")

    system_msg = """
You're a lead qualification expert for a YouTube short-form repurposing service. Score 0-10 based on:
1) contact info present and professional,
2) subscriber count and audience size indicate monetized/serious creator potential,
3) low Shorts dependence (prefer channels that mostly publish long-form),
4) high view velocity (avg >5k views/video OR total >500k recent views),
5) gaming niche relevance.
Return ONLY valid JSON array with objects containing:
{
  "score": 0-10 integer,
  "reason": "brief explanation",
  "outreachSubject": "compelling subject line",
  "outreachDraft": "short 2-3 sentence pitch"
}
Do not include any other text.
"""
    user_json = json.dumps([{
        'channelTitle': l['channelTitle'],
        'subscriberCount': l['subscriberCount'],
        'shortsPercentage': l['shortsPercentage'],
        'estimatedRecentViews': l['estimatedRecentViews'],
        'views90dEst': l.get('views90dEst', 0),
        'contactSnippet': l['contactSnippet']
    } for l in leads], indent=2)
    try:
        response = client.chat.completions.create(
            model=model_id,
            messages=[
                {"role": "system", "content": system_msg},
                {"role": "user", "content": user_json}
            ],
            temperature=0.3,
            max_tokens=1000
        )
        msg_content = response.choices[0].message.content

        # OpenRouter/OpenAI SDKs may return string or content-parts list.
        if isinstance(msg_content, str):
            content = msg_content.strip()
        elif isinstance(msg_content, list):
            parts = []
            for p in msg_content:
                if isinstance(p, dict) and p.get("type") == "text":
                    parts.append(p.get("text", ""))
                elif isinstance(p, str):
                    parts.append(p)
            content = "\n".join(parts).strip()
        else:
            content = ""

        if not content:
            logger.warning("Empty model response content; using heuristic scoring fallback")
            return heuristic_score_batch(leads)

        # Handle fenced JSON responses.
        if content.startswith("```"):
            content = content.strip("`")
            if content.lower().startswith("json"):
                content = content[4:].strip()

        scores = json.loads(content)
        return scores
    except Exception as e:
        logger.error(f"AI API error: {e}; using heuristic scoring fallback")
        return heuristic_score_batch(leads)

def write_report():
    conn = get_connection()
    cur = conn.cursor()
    today = datetime.utcnow().date().isoformat()
    cur.execute("SELECT * FROM gaming_leads WHERE status='scored' AND date(last_updated) = ?", (today,))
    rows = cur.fetchall()
    if not rows:
        conn.close()
        return None
    cols = [desc[0] for desc in cur.description]
    report_path = DATA_DIR / f"report_{datetime.utcnow().strftime('%Y-%m-%d')}.csv"
    with open(report_path, 'w', encoding='utf-8') as f:
        f.write(','.join(cols) + '\n')
        for row in rows:
            f.write(','.join(['' if v is None else str(v) for v in row]) + '\n')
    conn.close()
    return report_path

def cmd_status(channel_id, set_field=None, set_value=None):
    conn = get_connection()
    cur = conn.cursor()
    cur.execute("SELECT * FROM gaming_leads WHERE channelId = ?", (channel_id,))
    row = cur.fetchone()
    if not row:
        return f"Channel {channel_id} not found."
    cols = [desc[0] for desc in cur.description]
    data = dict(zip(cols, row))
    conn.close()
    if set_field and set_value:
        val = set_value
        if set_field in ('contactFound', 'contacted', 'started_work'):
            val = 1 if str(set_value).lower() in ('true','yes','1') else 0
        elif set_field in ('subscriberCount', 'estimatedRecentViews', 'score'):
            val = int(set_value)
        elif set_field in ('shortsPercentage'):
            val = float(set_value)
        conn2 = get_connection()
        update_lead(conn2, channel_id, {set_field: val})
        conn2.close()
        return f"Updated {set_field} = {val} for {channel_id}."
    else:
        lines = [f"Channel: {data['channelTitle']} ({channel_id})"]
        for k in cols:
            if k not in ('created_at', 'last_updated'):
                lines.append(f"  {k}: {data[k]}")
        return "\n".join(lines)

def cmd_cleanup():
    conn = get_connection()
    cur = conn.cursor()
    cutoff = (datetime.utcnow() - timedelta(days=30)).isoformat(sep=' ', timespec='seconds')
    cur.execute("DELETE FROM gaming_leads WHERE status='new' AND created_at < ?", (cutoff,))
    deleted = cur.rowcount
    conn.commit()
    conn.close()
    return f"Cleaned up {deleted} old new leads."

if __name__ == "__main__":
    import sys
    args = sys.argv[1:]
    if not args:
        print("Usage: gaming_leads.py [run|status <id> [set <field> <value>]|cleanup]")
        sys.exit(1)
    
    cmd = args[0]
    try:
        # Ensure DB exists for all commands (run/status/cleanup)
        init_db()

        if cmd == 'run':
            result = run_pipeline()
            print(json.dumps(result, indent=2))
        elif cmd == 'status':
            if len(args) < 2:
                print("Usage: status <channelId> [set <field> <value>]")
                sys.exit(1)
            ch = args[1]
            if len(args) >= 4 and args[2] == 'set':
                out = cmd_status(ch, args[3], args[4])
            else:
                out = cmd_status(ch)
            print(out)
        elif cmd == 'cleanup':
            out = cmd_cleanup()
            print(out)
        else:
            print(f"Unknown command: {cmd}")
            sys.exit(1)
    except Exception as e:
        logger.exception("Command failed")
        print(f"ERROR: {e}")
        sys.exit(1)
