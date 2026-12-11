# SafeCrowd backend (MVP)

A minimal shared hazard map for the SafeToo app: FastAPI + SQLite.

## Run

```bash
cd backend
python -m venv .venv && . .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements.txt
SAFECROWD_MODERATOR=choose-a-long-secret uvicorn main:app --host 0.0.0.0 --port 8000
```

Check: open `http://<computer-ip>:8000/api/health` on the phone's browser.

In the app: **SafeCrowd → ⚙ Server** → `http://<computer-ip>:8000`
(phone and computer on the same Wi-Fi). For use outside one network, put the
server behind HTTPS (any hosting, or a tunnel such as `cloudflared` or `ngrok`).

## API

| Method | Path | |
|---|---|---|
| POST | /api/hazards | create; the same `report_id` again returns the stored report (no duplicate) |
| GET | /api/hazards | list (`since`, `limit`) |
| GET | /api/hazards/{id} | one report |
| GET | /api/hazards/{id}/photo | photo |
| POST | /api/hazards/{id}/confirm | "the hazard is there" |
| POST | /api/hazards/{id}/resolve | "no longer there" |
| POST | /api/hazards/{id}/flag | "false information" |
| POST | /api/hazards/{id}/moderate | `{"status": "VERIFIED" \| "RESOLVED" \| "NONE"}`, needs `X-Moderator-Token` |

Every request except `/photo` and `/health` needs `X-User-Id` (UUID) and
`X-User-Token` (random secret). The first request registers the pair.

Rules (decided by the server, never taken from the app):

- new report: `UNVERIFIED`
- 3 confirmations from different users: `COMMUNITY_CONFIRMED`
- 3 "resolved" votes, or the moderator: `RESOLVED`
- only the moderator: `VERIFIED`
- one current vote per user and report; a new vote replaces the old one;
  authors cannot vote on their own reports
- 3 flags (and more flags than confirmations) hide a report from others
- photo: JPEG or PNG, at most 3 MB, content checked

Community confirmation is not an official statement that a route is safe.

## Бирге (going together)

| Method | Path | |
|---|---|---|
| POST | /api/trips | create a group (the organiser is its first member) |
| GET | /api/trips | upcoming open groups and my groups (`route_id`) |
| GET | /api/trips/{id} | one group with members |
| POST | /api/trips/{id}/join | ask to join (`adult: true` required) |
| POST | /api/trips/{id}/members/{user}/approve, /reject | organiser only; no more than `max_people` |
| POST | /api/trips/{id}/leave, /cancel | leave (member) or cancel (organiser) |
| POST | /api/trips/{id}/checkin | `{"kind": "start" \| "back"}`, members only |
| GET/POST | /api/trips/{id}/messages | group chat, approved members only |
| POST | /api/trips/{id}/report | complaint; 3 complaints hide a group from others |

Phone numbers are shown only to approved members of the same group. The
server does not send SMS or alert anyone: the app shows members who have not
checked back two hours after the turn-back time, and the others decide.

## SafeToo Assistant

`POST /api/assistant` answers questions in the app's chat. The AI key stays on
the server; the phone never sees it.

```bash
ANTHROPIC_API_KEY=sk-ant-... SAFETOO_AI_MODEL=claude-sonnet-5-5 \
  uvicorn main:app --host 0.0.0.0 --port 8000
```

- Body: `language` (ru/ky/en), `messages` (up to 12, the last from the user),
  `context` (route, tourist profile without name/phone/passport, SafeRisk,
  weather; up to 12 KB).
- The system prompt forbids inventing data and promising that a route is safe,
  and puts 112 first when someone may be in danger.
- 30 questions per user per hour. Without a key the endpoint answers 503 and
  the app shows its saved offline guidance instead.

## Tests

```bash
pip install -r requirements-dev.txt
pytest -q
```

## Moderator example

```bash
curl -X POST http://localhost:8000/api/hazards/<id>/moderate \
  -H "X-User-Id: 00000000-0000-4000-8000-000000000001" -H "X-User-Token: moderator-device-secret" \
  -H "X-Moderator-Token: $SAFECROWD_MODERATOR" -H "Content-Type: application/json" \
  -d '{"status": "VERIFIED"}'
```
