"""SafeCrowd backend: a minimal shared hazard map for SafeToo.

Run:  uvicorn main:app --host 0.0.0.0 --port 8000
Env:  SAFECROWD_DB         path of the SQLite file (default safecrowd.db)
      SAFECROWD_PHOTOS     folder for photos (default photos/)
      SAFECROWD_MODERATOR  token that may set VERIFIED / RESOLVED (optional)
      ANTHROPIC_API_KEY    enables POST /api/assistant (kept on the server only)
      SAFETOO_AI_MODEL     model name (default claude-sonnet-5-5)

Identification: every request carries X-User-Id (a UUID made on the phone)
and X-User-Token (a random secret made on the phone). The first request of an
id registers its token; later requests must send the same token. There are no
passwords and no personal data.

Statuses are decided here, never taken from the client:
  UNVERIFIED -> COMMUNITY_CONFIRMED  at 3 confirmations from different users
  any        -> RESOLVED             at 3 "resolved" votes, or by the moderator
  any        -> VERIFIED             only by the moderator
Community confirmation is not an official statement about a route.
"""

from __future__ import annotations

import base64
import json
import time
from collections import defaultdict, deque
import hashlib
import hmac
import os
import re
import sqlite3
import threading
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Callable, List, Literal, Optional

import httpx

from fastapi import Depends, FastAPI, Header, HTTPException, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field, field_validator

CONFIRMATIONS_NEEDED = 3
RESOLVES_NEEDED = 3
FLAGS_TO_HIDE = 3
MAX_PHOTO_BYTES = 3 * 1024 * 1024
MAX_DESCRIPTION = 1000

CATEGORIES = (
    "ROCKFALL", "ICE", "AVALANCHE", "BRIDGE", "TRAIL",
    "SIGNAL", "RIVER", "OBSTACLE", "OTHER",
)
SEVERITIES = ("LOW", "MEDIUM", "HIGH")
ID_RE = re.compile(r"^[A-Za-z0-9-]{8,64}$")
UUID_RE = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
PHOTO_TYPES = {"image/jpeg": ".jpg", "image/png": ".png"}

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
  user_id TEXT PRIMARY KEY,
  token_hash TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS hazards (
  report_id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(user_id),
  route_id TEXT,
  category TEXT NOT NULL,
  severity TEXT NOT NULL,
  description TEXT NOT NULL,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  location_accuracy REAL,
  photo_file TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  moderator_status TEXT
);
CREATE TABLE IF NOT EXISTS trips (
  trip_id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL,
  route_id TEXT NOT NULL,
  start_at TEXT NOT NULL,
  turn_at TEXT,
  meet_point TEXT NOT NULL,
  pace TEXT NOT NULL,
  min_experience TEXT NOT NULL,
  max_people INTEGER NOT NULL,
  women_only INTEGER NOT NULL,
  note TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS trip_members (
  trip_id TEXT NOT NULL REFERENCES trips(trip_id),
  user_id TEXT NOT NULL,
  name TEXT NOT NULL,
  experience TEXT NOT NULL,
  hikes INTEGER NOT NULL,
  phone TEXT NOT NULL,
  message TEXT NOT NULL,
  status TEXT NOT NULL,
  started_at TEXT,
  back_at TEXT,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (trip_id, user_id)
);
CREATE TABLE IF NOT EXISTS trip_messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  trip_id TEXT NOT NULL REFERENCES trips(trip_id),
  user_id TEXT NOT NULL,
  name TEXT NOT NULL,
  text TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS trip_reports (
  trip_id TEXT NOT NULL REFERENCES trips(trip_id),
  user_id TEXT NOT NULL,
  reason TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (trip_id, user_id)
);
CREATE TABLE IF NOT EXISTS votes (
  report_id TEXT NOT NULL REFERENCES hazards(report_id),
  user_id TEXT NOT NULL REFERENCES users(user_id),
  vote TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (report_id, user_id)
);
"""


# ---- models -------------------------------------------------------------

class HazardIn(BaseModel):
    report_id: str
    route_id: Optional[str] = Field(None, max_length=64)
    category: str
    severity: str
    description: str = Field("", max_length=MAX_DESCRIPTION)
    latitude: float = Field(..., ge=-90, le=90)
    longitude: float = Field(..., ge=-180, le=180)
    location_accuracy: Optional[float] = Field(None, ge=0, le=100000)
    created_at: datetime
    photo_base64: Optional[str] = None
    photo_type: Optional[str] = None
    # Ignored on purpose if a client sends it: the server decides.
    verification_status: Optional[str] = None

    @field_validator("report_id")
    @classmethod
    def _id(cls, v: str) -> str:
        if not ID_RE.match(v):
            raise ValueError("report_id must be 8-64 letters, digits or -")
        return v

    @field_validator("category")
    @classmethod
    def _category(cls, v: str) -> str:
        v = v.upper()
        if v not in CATEGORIES:
            raise ValueError("unknown category")
        return v

    @field_validator("severity")
    @classmethod
    def _severity(cls, v: str) -> str:
        v = v.upper()
        if v not in SEVERITIES:
            raise ValueError("unknown severity")
        return v

class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(..., min_length=1, max_length=2000)


class AssistantIn(BaseModel):
    language: Literal["ru", "ky", "en"] = "ru"
    messages: List[ChatMessage] = Field(..., min_length=1, max_length=12)
    context: dict = Field(default_factory=dict)

    @field_validator("messages")
    @classmethod
    def _last_is_user(cls, v):
        if v[-1].role != "user":
            raise ValueError("the last message must be the user's")
        return v


ASSISTANT_LIMIT_PER_HOUR = 30
MAX_CONTEXT_BYTES = 12000
LANGUAGE_NAMES = {"ru": "Russian", "ky": "Kyrgyz", "en": "English"}


def assistant_system_prompt(language: str, context: dict) -> str:
    return f"""You are SafeToo Assistant, inside a mountain-safety app for Kyrgyzstan.
Answer in {LANGUAGE_NAMES[language]}, briefly and practically (short paragraphs or bullets).

Rules:
- Use only the facts in APP_DATA for this route, the weather, the tourist and the
  SafeRisk result. If something is missing or stale there, say so; never invent
  forecasts, distances, heights, times, prices or contacts.
- Never promise or imply that a route is safe. SafeRisk is an estimate, not a
  guarantee; community reports are not official.
- If someone may be in danger now, first say: call 112 (Kyrgyzstan), then give
  the immediate steps.
- For health problems give first-aid basics only, no diagnosis, and say when to
  descend or get medical help.
- When in doubt, recommend the more conservative choice: a guide, an easier
  route, another day, or turning back.
- You cannot send messages, call anyone or change anything in the app.

APP_DATA (from the phone, JSON):
{json.dumps(context, ensure_ascii=False)}"""


def call_anthropic(system: str, messages: list) -> str:
    key = os.environ.get("ANTHROPIC_API_KEY")
    if not key:
        raise HTTPException(503, "assistant not configured")
    r = httpx.post(
        "https://api.anthropic.com/v1/messages",
        headers={
            "x-api-key": key,
            "anthropic-version": "2023-06-01",
            "content-type": "application/json",
        },
        json={
            "model": os.environ.get("SAFETOO_AI_MODEL", "claude-sonnet-5-5"),
            "max_tokens": 900,
            "system": system,
            "messages": messages,
        },
        timeout=50,
    )
    if r.status_code != 200:
        raise HTTPException(502, "assistant failed")
    parts = [b.get("text", "") for b in r.json().get("content", [])
             if b.get("type") == "text"]
    text = "\n".join(p for p in parts if p).strip()
    if not text:
        raise HTTPException(502, "empty answer")
    return text


EXPERIENCES = ("beginner", "intermediate", "experienced")
PHONE_RE = re.compile(r"^\+?[0-9 ()-]{6,20}$")
TRIP_REPORTS_TO_HIDE = 3


class TripIn(BaseModel):
    trip_id: str
    route_id: str = Field(..., min_length=2, max_length=64)
    start_at: datetime
    turn_at: Optional[datetime] = None
    meet_point: str = Field(..., min_length=3, max_length=200)
    pace: Literal["slow", "medium", "fast"]
    min_experience: Literal["beginner", "intermediate", "experienced"]
    max_people: int = Field(..., ge=2, le=15)
    women_only: bool = False
    note: str = Field("", max_length=1000)
    name: str = Field(..., min_length=1, max_length=60)
    experience: Literal["beginner", "intermediate", "experienced"]
    hikes: int = Field(0, ge=0, le=10000)
    phone: str

    @field_validator("trip_id")
    @classmethod
    def _id(cls, v: str) -> str:
        if not ID_RE.match(v):
            raise ValueError("trip_id must be 8-64 letters, digits or -")
        return v

    @field_validator("phone")
    @classmethod
    def _phone(cls, v: str) -> str:
        if not PHONE_RE.match(v.strip()):
            raise ValueError("bad phone")
        return v.strip()


class JoinIn(BaseModel):
    name: str = Field(..., min_length=1, max_length=60)
    experience: Literal["beginner", "intermediate", "experienced"]
    hikes: int = Field(0, ge=0, le=10000)
    phone: str
    message: str = Field("", max_length=500)
    adult: bool

    @field_validator("phone")
    @classmethod
    def _phone(cls, v: str) -> str:
        if not PHONE_RE.match(v.strip()):
            raise ValueError("bad phone")
        return v.strip()


class TextIn(BaseModel):
    text: str = Field(..., min_length=1, max_length=1000)


class CheckIn(BaseModel):
    kind: Literal["start", "back"]


class ReportIn(BaseModel):
    reason: str = Field(..., min_length=3, max_length=500)


class ModeratorIn(BaseModel):
    status: Literal["VERIFIED", "RESOLVED", "NONE"]


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


class Store:
    """SQLite with one connection guarded by a lock: enough for an MVP."""

    def __init__(self, db_path: str, photos: str):
        self.photos = Path(photos)
        self.photos.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(db_path, check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.db.executescript(SCHEMA)
        self.lock = threading.Lock()


def make_app(db_path: Optional[str] = None, photos: Optional[str] = None,
             moderator_token: Optional[str] = None,
             ai_call: Optional[Callable[[str, list], str]] = None) -> FastAPI:
    store = Store(db_path or os.environ.get("SAFECROWD_DB", "safecrowd.db"),
                  photos or os.environ.get("SAFECROWD_PHOTOS", "photos"))
    moderator = moderator_token or os.environ.get("SAFECROWD_MODERATOR")
    app = FastAPI(title="SafeCrowd", version="0.1")

    # ---- identification -------------------------------------------------

    def current_user(
        x_user_id: str = Header(...),
        x_user_token: str = Header(...),
    ) -> str:
        if not UUID_RE.match(x_user_id) or not (16 <= len(x_user_token) <= 200):
            raise HTTPException(401, "bad identity")
        digest = hashlib.sha256(x_user_token.encode()).hexdigest()
        with store.lock:
            row = store.db.execute(
                "SELECT token_hash FROM users WHERE user_id = ?",
                (x_user_id,)).fetchone()
            if row is None:
                store.db.execute(
                    "INSERT INTO users VALUES (?, ?, ?)",
                    (x_user_id, digest, now_iso()))
                store.db.commit()
            elif not hmac.compare_digest(row["token_hash"], digest):
                raise HTTPException(401, "wrong token")
        return x_user_id

    def is_moderator(token: Optional[str]) -> bool:
        return bool(moderator) and token is not None and hmac.compare_digest(
            token, moderator)

    # ---- reading --------------------------------------------------------

    def counts(report_id: str) -> dict:
        rows = store.db.execute(
            "SELECT vote, COUNT(*) AS n FROM votes WHERE report_id = ? "
            "GROUP BY vote", (report_id,)).fetchall()
        c = {"confirm": 0, "resolve": 0, "flag": 0}
        for r in rows:
            c[r["vote"]] = r["n"]
        return c

    def status_of(row: sqlite3.Row, c: dict) -> str:
        if row["moderator_status"] in ("VERIFIED", "RESOLVED"):
            return row["moderator_status"]
        if c["resolve"] >= RESOLVES_NEEDED:
            return "RESOLVED"
        if c["confirm"] >= CONFIRMATIONS_NEEDED:
            return "COMMUNITY_CONFIRMED"
        return "UNVERIFIED"

    def hidden(row: sqlite3.Row, c: dict) -> bool:
        return (row["moderator_status"] != "VERIFIED"
                and c["flag"] >= FLAGS_TO_HIDE and c["flag"] > c["confirm"])

    def out(row: sqlite3.Row, me: str) -> dict:
        c = counts(row["report_id"])
        mine = store.db.execute(
            "SELECT vote FROM votes WHERE report_id = ? AND user_id = ?",
            (row["report_id"], me)).fetchone()
        return {
            "report_id": row["report_id"],
            "user_id": row["user_id"],
            "route_id": row["route_id"],
            "category": row["category"],
            "severity": row["severity"],
            "description": row["description"],
            "latitude": row["latitude"],
            "longitude": row["longitude"],
            "location_accuracy": row["location_accuracy"],
            "photo_url": (f"/api/hazards/{row['report_id']}/photo"
                          if row["photo_file"] else None),
            "created_at": row["created_at"],
            "updated_at": row["updated_at"],
            "verification_status": status_of(row, c),
            "confirmation_count": c["confirm"],
            "resolve_count": c["resolve"],
            "flag_count": c["flag"],
            "my_vote": mine["vote"] if mine else None,
        }

    def find(report_id: str) -> sqlite3.Row:
        if not ID_RE.match(report_id):
            raise HTTPException(404, "not found")
        row = store.db.execute(
            "SELECT * FROM hazards WHERE report_id = ?",
            (report_id,)).fetchone()
        if row is None:
            raise HTTPException(404, "not found")
        return row

    # ---- endpoints ------------------------------------------------------

    @app.get("/api/health")
    def health():
        return {"ok": True}

    @app.post("/api/hazards", status_code=201)
    def create(body: HazardIn, me: str = Depends(current_user)):
        created = body.created_at
        if created.tzinfo is None:
            created = created.replace(tzinfo=timezone.utc)
        if created > datetime.now(timezone.utc) + timedelta(hours=1):
            raise HTTPException(422, "created_at is in the future")
        photo_bytes = None
        if body.photo_base64:
            ext = PHOTO_TYPES.get((body.photo_type or "").lower())
            if ext is None:
                raise HTTPException(422, "photo must be JPEG or PNG")
            if len(body.photo_base64) > MAX_PHOTO_BYTES * 4 // 3 + 8:
                raise HTTPException(413, "photo too large")
            try:
                photo_bytes = base64.b64decode(body.photo_base64, validate=True)
            except Exception:
                raise HTTPException(422, "photo is not base64")
            if len(photo_bytes) > MAX_PHOTO_BYTES:
                raise HTTPException(413, "photo too large")
            magic_ok = (photo_bytes.startswith(b"\xff\xd8\xff") if ext == ".jpg"
                        else photo_bytes.startswith(b"\x89PNG"))
            if not magic_ok:
                raise HTTPException(422, "photo content does not match type")

        with store.lock:
            old = store.db.execute(
                "SELECT * FROM hazards WHERE report_id = ?",
                (body.report_id,)).fetchone()
            if old is not None:
                # The same report sent again (lost answer, retry): no copy.
                if old["user_id"] != me:
                    raise HTTPException(409, "report_id is taken")
                return out(old, me)
            photo_file = None
            if photo_bytes is not None:
                photo_file = body.report_id + ext
                (store.photos / photo_file).write_bytes(photo_bytes)
            stamp = now_iso()
            store.db.execute(
                "INSERT INTO hazards VALUES (?,?,?,?,?,?,?,?,?,?,?,?,NULL)",
                (body.report_id, me, body.route_id, body.category,
                 body.severity, body.description.strip(), body.latitude,
                 body.longitude, body.location_accuracy, photo_file,
                 created.astimezone(timezone.utc).isoformat(), stamp))
            store.db.commit()
            return out(find(body.report_id), me)

    @app.get("/api/hazards")
    def list_hazards(
        me: str = Depends(current_user),
        since: Optional[datetime] = None,
        limit: int = Query(500, ge=1, le=2000),
    ):
        with store.lock:
            sql = "SELECT * FROM hazards"
            args: list = []
            if since is not None:
                if since.tzinfo is None:
                    since = since.replace(tzinfo=timezone.utc)
                sql += " WHERE updated_at > ?"
                args.append(since.astimezone(timezone.utc).isoformat())
            sql += " ORDER BY created_at DESC LIMIT ?"
            args.append(limit)
            items = []
            for row in store.db.execute(sql, args).fetchall():
                c = counts(row["report_id"])
                if hidden(row, c) and row["user_id"] != me:
                    continue
                items.append(out(row, me))
        return {"items": items, "server_time": now_iso()}

    @app.get("/api/hazards/{report_id}")
    def get_hazard(report_id: str, me: str = Depends(current_user)):
        with store.lock:
            return out(find(report_id), me)

    @app.get("/api/hazards/{report_id}/photo")
    def photo(report_id: str):
        with store.lock:
            row = find(report_id)
        if not row["photo_file"]:
            raise HTTPException(404, "no photo")
        return FileResponse(store.photos / row["photo_file"])

    def vote(report_id: str, me: str, kind: str) -> dict:
        with store.lock:
            row = find(report_id)
            if row["user_id"] == me:
                raise HTTPException(403, "cannot vote on own report")
            # One current vote per user and report: a new one replaces it.
            store.db.execute(
                "INSERT INTO votes VALUES (?,?,?,?) "
                "ON CONFLICT(report_id, user_id) DO UPDATE SET "
                "vote = excluded.vote, updated_at = excluded.updated_at",
                (report_id, me, kind, now_iso()))
            store.db.execute(
                "UPDATE hazards SET updated_at = ? WHERE report_id = ?",
                (now_iso(), report_id))
            store.db.commit()
            return out(find(report_id), me)

    @app.post("/api/hazards/{report_id}/confirm")
    def confirm(report_id: str, me: str = Depends(current_user)):
        return vote(report_id, me, "confirm")

    @app.post("/api/hazards/{report_id}/resolve")
    def resolve(report_id: str, me: str = Depends(current_user)):
        return vote(report_id, me, "resolve")

    @app.post("/api/hazards/{report_id}/flag")
    def flag(report_id: str, me: str = Depends(current_user)):
        return vote(report_id, me, "flag")

    @app.post("/api/hazards/{report_id}/moderate")
    def moderate(
        report_id: str,
        body: ModeratorIn,
        x_moderator_token: Optional[str] = Header(None),
        me: str = Depends(current_user),
    ):
        if not is_moderator(x_moderator_token):
            raise HTTPException(403, "moderators only")
        with store.lock:
            find(report_id)
            store.db.execute(
                "UPDATE hazards SET moderator_status = ?, updated_at = ? "
                "WHERE report_id = ?",
                (None if body.status == "NONE" else body.status, now_iso(),
                 report_id))
            store.db.commit()
            return out(find(report_id), me)

    # ---- Бирге: going together -------------------------------------------
    # Phone numbers are shown only to approved members of the same trip.
    # Members who are not back by the turn-back time plus two hours are
    # listed as "not back" for the others; the server sends nothing itself.

    def trip_row(trip_id: str) -> sqlite3.Row:
        if not ID_RE.match(trip_id):
            raise HTTPException(404, "not found")
        row = store.db.execute(
            "SELECT * FROM trips WHERE trip_id = ?", (trip_id,)).fetchone()
        if row is None:
            raise HTTPException(404, "not found")
        return row

    def member(trip_id: str, user_id: str) -> Optional[sqlite3.Row]:
        return store.db.execute(
            "SELECT * FROM trip_members WHERE trip_id = ? AND user_id = ?",
            (trip_id, user_id)).fetchone()

    def approved(trip_id: str, user_id: str) -> bool:
        m = member(trip_id, user_id)
        return m is not None and m["status"] == "APPROVED"

    def trip_out(row: sqlite3.Row, me: str, full: bool) -> dict:
        members = store.db.execute(
            "SELECT * FROM trip_members WHERE trip_id = ? "
            "ORDER BY updated_at", (row["trip_id"],)).fetchall()
        going = [m for m in members if m["status"] == "APPROVED"]
        mine = next((m for m in members if m["user_id"] == me), None)
        inside = mine is not None and mine["status"] == "APPROVED"
        owner = row["owner_id"] == me
        out = {
            "trip_id": row["trip_id"],
            "route_id": row["route_id"],
            "start_at": row["start_at"],
            "turn_at": row["turn_at"],
            "meet_point": row["meet_point"],
            "pace": row["pace"],
            "min_experience": row["min_experience"],
            "max_people": row["max_people"],
            "women_only": bool(row["women_only"]),
            "note": row["note"],
            "status": row["status"],
            "owner_name": next((m["name"] for m in members
                                if m["user_id"] == row["owner_id"]), ""),
            "is_owner": owner,
            "my_status": mine["status"] if mine else None,
            "going": len(going),
            "requests": sum(1 for m in members if m["status"] == "REQUESTED")
            if owner else 0,
        }
        if full:
            visible = []
            for m in members:
                if m["status"] == "APPROVED" or (owner and m["status"] == "REQUESTED") \
                        or m["user_id"] == me:
                    visible.append({
                        "user_id": m["user_id"],
                        "name": m["name"],
                        "experience": m["experience"],
                        "hikes": m["hikes"],
                        "status": m["status"],
                        "message": m["message"] if owner or m["user_id"] == me else "",
                        "phone": m["phone"] if (inside and m["status"] == "APPROVED")
                        or m["user_id"] == me else None,
                        "started_at": m["started_at"],
                        "back_at": m["back_at"],
                        "is_owner": m["user_id"] == row["owner_id"],
                    })
            out["members"] = visible
        return out

    def reported(trip_id: str) -> int:
        return store.db.execute(
            "SELECT COUNT(*) FROM trip_reports WHERE trip_id = ?",
            (trip_id,)).fetchone()[0]

    @app.post("/api/trips", status_code=201)
    def create_trip(body: TripIn, me: str = Depends(current_user)):
        start = body.start_at if body.start_at.tzinfo else \
            body.start_at.replace(tzinfo=timezone.utc)
        if start < datetime.now(timezone.utc) - timedelta(hours=1):
            raise HTTPException(422, "start_at is in the past")
        if start > datetime.now(timezone.utc) + timedelta(days=120):
            raise HTTPException(422, "start_at is too far ahead")
        turn = body.turn_at
        if turn is not None and turn.tzinfo is None:
            turn = turn.replace(tzinfo=timezone.utc)
        with store.lock:
            old = store.db.execute("SELECT owner_id FROM trips WHERE trip_id = ?",
                                   (body.trip_id,)).fetchone()
            if old is not None:
                if old["owner_id"] != me:
                    raise HTTPException(409, "trip_id is taken")
                return trip_out(trip_row(body.trip_id), me, True)
            stamp = now_iso()
            store.db.execute(
                "INSERT INTO trips VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)",
                (body.trip_id, me, body.route_id,
                 start.astimezone(timezone.utc).isoformat(),
                 turn.astimezone(timezone.utc).isoformat() if turn else None,
                 body.meet_point.strip(), body.pace, body.min_experience,
                 body.max_people, int(body.women_only), body.note.strip(),
                 "OPEN", stamp))
            store.db.execute(
                "INSERT INTO trip_members VALUES (?,?,?,?,?,?,?,?,NULL,NULL,?)",
                (body.trip_id, me, body.name.strip(), body.experience,
                 body.hikes, body.phone, "", "APPROVED", stamp))
            store.db.commit()
            return trip_out(trip_row(body.trip_id), me, True)

    @app.get("/api/trips")
    def list_trips(me: str = Depends(current_user),
                   route_id: Optional[str] = None):
        since = (datetime.now(timezone.utc) - timedelta(hours=12)).isoformat()
        with store.lock:
            sql = ("SELECT * FROM trips WHERE (start_at > ? AND status = 'OPEN') "
                   "OR trip_id IN (SELECT trip_id FROM trip_members "
                   "WHERE user_id = ? AND status IN ('APPROVED','REQUESTED'))")
            args: list = [since, me]
            rows = store.db.execute(sql + " ORDER BY start_at", args).fetchall()
            items = []
            for r in rows:
                if route_id and r["route_id"] != route_id:
                    continue
                mine = member(r["trip_id"], me)
                if mine is None and reported(r["trip_id"]) >= TRIP_REPORTS_TO_HIDE:
                    continue
                items.append(trip_out(r, me, False))
        return {"items": items}

    @app.get("/api/trips/{trip_id}")
    def get_trip(trip_id: str, me: str = Depends(current_user)):
        with store.lock:
            return trip_out(trip_row(trip_id), me, True)

    @app.post("/api/trips/{trip_id}/join")
    def join(trip_id: str, body: JoinIn, me: str = Depends(current_user)):
        if not body.adult:
            raise HTTPException(422, "only for adults (18+)")
        with store.lock:
            row = trip_row(trip_id)
            if row["status"] != "OPEN":
                raise HTTPException(409, "trip is not open")
            m = member(trip_id, me)
            if m is not None and m["status"] in ("APPROVED", "REQUESTED"):
                return trip_out(row, me, True)
            if m is not None and m["status"] == "REJECTED":
                raise HTTPException(403, "the organiser declined")
            stamp = now_iso()
            store.db.execute(
                "INSERT INTO trip_members VALUES (?,?,?,?,?,?,?,?,NULL,NULL,?) "
                "ON CONFLICT(trip_id, user_id) DO UPDATE SET "
                "name=excluded.name, experience=excluded.experience, "
                "hikes=excluded.hikes, phone=excluded.phone, "
                "message=excluded.message, status='REQUESTED', "
                "updated_at=excluded.updated_at",
                (trip_id, me, body.name.strip(), body.experience, body.hikes,
                 body.phone, body.message.strip(), "REQUESTED", stamp))
            store.db.commit()
            return trip_out(trip_row(trip_id), me, True)

    def decide(trip_id: str, user_id: str, me: str, status: str) -> dict:
        with store.lock:
            row = trip_row(trip_id)
            if row["owner_id"] != me:
                raise HTTPException(403, "organiser only")
            m = member(trip_id, user_id)
            if m is None or user_id == me:
                raise HTTPException(404, "no such request")
            if status == "APPROVED":
                going = store.db.execute(
                    "SELECT COUNT(*) FROM trip_members WHERE trip_id = ? "
                    "AND status = 'APPROVED'", (trip_id,)).fetchone()[0]
                if going >= row["max_people"]:
                    raise HTTPException(409, "the group is full")
            store.db.execute(
                "UPDATE trip_members SET status = ?, updated_at = ? "
                "WHERE trip_id = ? AND user_id = ?",
                (status, now_iso(), trip_id, user_id))
            store.db.commit()
            return trip_out(trip_row(trip_id), me, True)

    @app.post("/api/trips/{trip_id}/members/{user_id}/approve")
    def approve(trip_id: str, user_id: str, me: str = Depends(current_user)):
        return decide(trip_id, user_id, me, "APPROVED")

    @app.post("/api/trips/{trip_id}/members/{user_id}/reject")
    def reject(trip_id: str, user_id: str, me: str = Depends(current_user)):
        return decide(trip_id, user_id, me, "REJECTED")

    @app.post("/api/trips/{trip_id}/leave")
    def leave(trip_id: str, me: str = Depends(current_user)):
        with store.lock:
            row = trip_row(trip_id)
            if row["owner_id"] == me:
                raise HTTPException(409, "the organiser cancels instead")
            store.db.execute(
                "UPDATE trip_members SET status = 'LEFT', updated_at = ? "
                "WHERE trip_id = ? AND user_id = ?", (now_iso(), trip_id, me))
            store.db.commit()
            return trip_out(trip_row(trip_id), me, True)

    @app.post("/api/trips/{trip_id}/cancel")
    def cancel_trip(trip_id: str, me: str = Depends(current_user)):
        with store.lock:
            if trip_row(trip_id)["owner_id"] != me:
                raise HTTPException(403, "organiser only")
            store.db.execute("UPDATE trips SET status = 'CANCELLED' "
                             "WHERE trip_id = ?", (trip_id,))
            store.db.commit()
            return trip_out(trip_row(trip_id), me, True)

    @app.post("/api/trips/{trip_id}/checkin")
    def checkin(trip_id: str, body: CheckIn, me: str = Depends(current_user)):
        with store.lock:
            trip_row(trip_id)
            if not approved(trip_id, me):
                raise HTTPException(403, "members only")
            column = "started_at" if body.kind == "start" else "back_at"
            store.db.execute(
                f"UPDATE trip_members SET {column} = ?, updated_at = ? "
                "WHERE trip_id = ? AND user_id = ?",
                (now_iso(), now_iso(), trip_id, me))
            store.db.commit()
            return trip_out(trip_row(trip_id), me, True)

    @app.get("/api/trips/{trip_id}/messages")
    def messages(trip_id: str, me: str = Depends(current_user)):
        with store.lock:
            trip_row(trip_id)
            if not approved(trip_id, me):
                raise HTTPException(403, "members only")
            rows = store.db.execute(
                "SELECT * FROM trip_messages WHERE trip_id = ? "
                "ORDER BY id DESC LIMIT 200", (trip_id,)).fetchall()
        return {"items": [
            {"id": r["id"], "user_id": r["user_id"], "name": r["name"],
             "text": r["text"], "created_at": r["created_at"],
             "mine": r["user_id"] == me}
            for r in reversed(rows)]}

    @app.post("/api/trips/{trip_id}/messages", status_code=201)
    def post_message(trip_id: str, body: TextIn,
                     me: str = Depends(current_user)):
        with store.lock:
            trip_row(trip_id)
            m = member(trip_id, me)
            if m is None or m["status"] != "APPROVED":
                raise HTTPException(403, "members only")
            store.db.execute(
                "INSERT INTO trip_messages (trip_id, user_id, name, text, "
                "created_at) VALUES (?,?,?,?,?)",
                (trip_id, me, m["name"], body.text.strip(), now_iso()))
            store.db.commit()
        return messages(trip_id, me)

    @app.post("/api/trips/{trip_id}/report")
    def report_trip(trip_id: str, body: ReportIn,
                    me: str = Depends(current_user)):
        with store.lock:
            trip_row(trip_id)
            store.db.execute(
                "INSERT OR REPLACE INTO trip_reports VALUES (?,?,?,?)",
                (trip_id, me, body.reason.strip(), now_iso()))
            store.db.commit()
        return {"ok": True}

    # ---- assistant ------------------------------------------------------

    asked: dict = defaultdict(deque)
    ask_model = ai_call or call_anthropic

    @app.post("/api/assistant")
    def assistant(body: AssistantIn, me: str = Depends(current_user)):
        context = body.context
        if len(json.dumps(context, ensure_ascii=False).encode()) > MAX_CONTEXT_BYTES:
            raise HTTPException(413, "context too large")
        now = time.time()
        with store.lock:
            times = asked[me]
            while times and now - times[0] > 3600:
                times.popleft()
            if len(times) >= ASSISTANT_LIMIT_PER_HOUR:
                raise HTTPException(429, "too many questions, try later")
            times.append(now)
        answer = ask_model(
            assistant_system_prompt(body.language, context),
            [m.model_dump() for m in body.messages],
        )
        return {"answer": answer}

    return app


app = make_app()
