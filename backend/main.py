"""SafeCrowd backend: a minimal shared hazard map for SafeToo.

Run:  uvicorn main:app --host 0.0.0.0 --port 8000
Env:  SAFECROWD_DB         path of the SQLite file (default safecrowd.db)
      SAFECROWD_PHOTOS     folder for photos (default photos/)
      SAFECROWD_MODERATOR  token that may set VERIFIED / RESOLVED (optional)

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
import hashlib
import hmac
import os
import re
import sqlite3
import threading
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Literal, Optional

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
             moderator_token: Optional[str] = None) -> FastAPI:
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

    return app


app = make_app()
