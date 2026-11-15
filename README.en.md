# Growing with AI · Task Tracker

[Русская версия](README.md)

A task tracker for the "Growing with AI" project: the owner creates and reviews tasks, an AI assistant picks them up, does the work and submits it for review through an API.

**Live project:** https://tracker.evskakunova-ai.ru (login required, demo access on request)

## The problem it solves

Project tasks were scattered across AI chats, Telegram and notes: closed tasks still looked open, and it was unclear what the assistant had delivered and what was waiting for review. The tracker gives one place to see all tasks by area, with assignee, deadline, result and the reason for any delay.

## Who it is for

- **The owner** creates tasks, accepts results, manages users, categories and the API key.
- **The AI assistant** (Claude Code, Codex or any agent) takes tasks through the API, changes status, writes comments, attaches a result as a file or link and proposes new tasks (no more than 5 unaccepted at a time).

## Stack

Node.js 22 (built-in `node:sqlite`), Express, plain HTML/CSS/JS with no frameworks, Docker Compose, nightly backups. Built by vibe coding in Claude Code over three iterations.

## Screenshots

| Board | Task card | Mobile |
|---|---|---|
| ![Board](images/01-board.png) | ![Task card](images/02-task-card.png) | ![Mobile](images/03-mobile.png) |

Specification: `info/TZ.md` (Russian). Test report: `info/testing.md` (Russian).

## Run locally

Requires Node.js 22.5 or newer (uses the built-in `node:sqlite`).

```bash
npm install
cp .env.example .env.local   # set the owner and assistant passwords
npm run dev                  # http://localhost:3000
npm test                     # automated tests on a temporary database
```

Passwords from `.env.local` are used only on first start, when the database is empty. After that they are changed in the profile.

## Run in Docker

```bash
docker compose up -d --build
```

The database and files live in the `tracker-data` volume (`/data` inside the container).

## Assistant API

The owner issues a key in Settings. Every request carries the header `Authorization: Bearer <key>`.

| Request | What it does |
|---|---|
| `GET /api/tasks?mine=1&status=new` | my tasks |
| `GET /api/tasks/:id` | a task with its history |
| `PATCH /api/tasks/:id` | status (New → In progress → In review), `overdue_reason`, `overdue_comment`, `comment` |
| `POST /api/tasks/:id/comments` | comment `{ "text": "..." }` |
| `POST /api/tasks/:id/result` | result: JSON `{ "result_url": "https://..." }` or multipart with a `file` field (up to 20 MB) |
| `POST /api/proposals` | propose a task (no more than 5 unaccepted) |

Overdue reasons: `waiting_owner`, `waiting_external`, `no_access`, `underestimated`, `priority_changed`, `other` (requires a comment).

Note: the interface itself is in Russian.
