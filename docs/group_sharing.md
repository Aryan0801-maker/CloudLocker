# Group Sharing / Group File Sharing — Design & Documentation

> Cloud-Based Digital Locker · Flutter + FastAPI + Supabase (PostgreSQL)
> This document is the write-up for the Group Sharing feature: database design,
> REST API, request flows, access control, and every file that was added or changed.

---

## 1. Feature Overview (beginner-friendly)

A user can:

1. **Create a group** (e.g. "College Project") — the creator automatically becomes the **OWNER**.
2. **Invite** other registered users by email. The invitation is stored with status `PENDING`.
3. The invited user **Accepts** or **Rejects** the invitation:
   * `ACCEPTED` → the user is inserted into `share_group_members` (role `MEMBER`).
   * `REJECTED` → the user stays outside the group. No membership, no file access.
4. **Share a file with the group** — the file is recorded in `group_files`.
5. **Access control**: a user can read group files **only if** they are an accepted
   member of that group. All checks happen on the **server** (FastAPI), never only in the UI.

> **Database note:** the spec you received mentions MySQL; this project is already
> built on **Supabase (PostgreSQL)**, so the real migration is
> `backend/supabase/migrations/007_group_invitations.sql` (Postgres).
> A MySQL-compatible version of the same DDL is in [§8](#8-mysql-equivalent-sql).

---

## 2. Entity Relationship (ER) Diagram

```
 USERS                          SHARE_GROUPS (a.k.a. "groups")
┌──────────────┐                ┌─────────────────────────────┐
│ user_id (PK) │───┐           │ id            (PK)          │
│ name         │   │ 1        │ owner_id  (FK → users)       │
│ email        │   │           │ name / description / icon    │
└──────────────┘   │           │ created_at                  │
                   │           └──────────┬──────────────────┘
                   │                      │
                   │        ┌─────────────┼─────────────────────────┐
                   │        │ 1           │ 1                       │ 1
                   │        ▼             ▼                         ▼
                   │   SHARE_GROUP_MEMBERS          GROUP_INVITATIONS      GROUP_FILES
                   │   ┌─────────────────────┐     ┌────────────────────┐  ┌──────────────────┐
                   ├──<│ id         (PK)     │     │ invitation_id (PK) │  │ group_file_id(PK)│
                   │   │ group_id   (FK)     │     │ group_id     (FK)  │  │ group_id    (FK) │
                   │   │ user_id    (FK)     │     │ sender_id    (FK) ─┘  │ file_id     (FK) │
                   │   │ role       OWNER/   │     │ receiver_id  (FK) ─┐  │ shared_by   (FK) │
                   │   │            MEMBER   │     │ status  PENDING/   │  │ role  viewer/    │
                   │   │ added_at            │     │           ACCEPTED/│  │       editor     │
                   │   └─────────┬───────────┘     │           REJECTED │  │ allow_download   │
                   │             │                 │ created_at         │  │ shared_at        │
                   │             │                 │ responded_at       │  └────────┬─────────┘
                   │             │                 └────────────────────┘           │
                   │             │ 1                              ▲                 │ 1
                   │             │                                │                 │
                   │             ▼                                │                 ▼
                   │        USERS (members)    USERS (sender ─────┘        DOCUMENTS (files)
                   │                                        receiver)      ┌──────────────────┐
                   │                                                        │ document_id (PK) │
                   │                                                        │ user_id, file_name│
                   └──────────► also owner of groups                       └──────────────────┘

 FILE_SHARES (per-member fan-out, keeps E2E keys working)
┌──────────────────────────────────────┐
│ id (PK)                              │
│ file_id (FK → documents)             │
│ shared_with_user_id (FK → users)     │
│ owner_id, shared_by (FK → users)     │
│ role, allow_download, expires_at     │
│ group_id (FK → share_groups)  ◄── tagged when shared via a group
│ recipient_key (E2E wrapped key)      │
└──────────────────────────────────────┘
```

Relationships (spec §13):

* `USERS 1 ──< GROUPS` — a user creates groups (`share_groups.owner_id`).
* `GROUPS 1 ──< GROUP_MEMBERS >── USERS` — accepted members only.
* `USERS 1 ──< GROUP_INVITATIONS >── GROUPS` — sender **and** receiver are users.
* `GROUPS 1 ──< GROUP_FILES >── DOCUMENTS` — which file belongs to which group.
* Indexes: `group_id`, `user_id` (sender/receiver), `status`, `file_id` — all present in the migration.

---

## 3. Database Changes (`007_group_invitations.sql`)

| Change | Why |
|---|---|
| `ALTER TABLE share_group_members ADD role VARCHAR(10) CHECK ('OWNER','MEMBER')` | Spec §4 roles |
| Backfill: insert creator rows as `OWNER` | Creator must appear as member/admin |
| `CREATE TABLE group_invitations` | Spec §2 — PENDING/ACCEPTED/REJECTED storage |
| `UNIQUE INDEX ... (group_id, receiver_id) WHERE status='PENDING'` | Blocks duplicate pending invitations at the DB level |
| `CREATE TABLE group_files` | Spec §6 — file ↔ group association with `UNIQUE(group_id, file_id)` |
| Indexes on `group_id`, `receiver_id`, `sender_id`, `status`, `file_id` | Spec §13 |
| RLS policies (service-role only) | Same pattern as every other table in this project |

**Run it:** open Supabase → SQL Editor → paste `backend/supabase/migrations/007_group_invitations.sql` → Run.
The script is idempotent (safe to re-run). Restart the backend afterwards.

---

## 4. REST API (spec §11)

All routes require `Authorization: Bearer <JWT>` (existing auth guard) and return
`401` without it. Base URL: `http://127.0.0.1:8000`.

| Method | Path | Who | Purpose |
|---|---|---|---|
| POST | `/groups` | any user | Create group (creator → OWNER) |
| GET | `/groups` | user | List groups I own **or** joined |
| GET | `/groups/{id}` | member | Group detail + members + `my_role` |
| GET | `/groups/{id}/members` | member | Member list with roles |
| POST | `/groups/{id}/invite` | **any member** | Invite by email → `PENDING` |
| POST | `/groups/{id}/members` | **any member** | Same as `/invite` (kept for backward compatibility) |
| DELETE | `/groups/{id}/members/{uid}` | **any member** (or self = leave) | Remove a member + revoke group shares; the owner can be neither removed nor allowed to leave |
| DELETE | `/groups/{id}` | **owner** | Delete group (cascades) |
| POST | `/groups/{id}/files` | **member + file owner** | Share my file with the group |
| GET | `/groups/{id}/files` | member | List files shared with the group |
| POST | `/groups/share` | member | Legacy alias of `/groups/{id}/files` |
| GET | `/group-invitations` | receiver | My invitations (optional `?status=PENDING`) |
| POST | `/group-invitations/{id}/accept` | **receiver** | ACCEPTED + insert membership |
| POST | `/group-invitations/{id}/reject` | **receiver** | REJECTED, no membership |

### Examples

```http
POST /groups
{ "name": "College Project", "description": "Cloud Locker Project" }
→ 200 { "id": "...", "role": "OWNER", "member_count": 1, ... }

POST /groups/{group_id}/invite
{ "email": "user@example.com" }
→ 200 { "message": "Invitation sent to user@example.com", "invitation": { "status": "PENDING", ... } }
→ 404 unknown email · 400 self-invite · 403 non-owner · 409 already member / duplicate pending

GET /group-invitations
→ 200 [ { "invitation_id", "group_name", "sender_name", "status": "PENDING", ... } ]

POST /group-invitations/{invitation_id}/accept
→ 200 { "message": "You joined 'College Project'", "status": "ACCEPTED", "group": {...} }
→ 403 not the receiver · 409 not PENDING (already accepted/rejected) · 404 unknown

POST /group-invitations/{invitation_id}/reject
→ 200 { "message": "Group invitation rejected.", "status": "REJECTED" }

POST /groups/{group_id}/files
{ "file_id": "FILE_ID", "role": "viewer", "allow_download": true }
→ 200 { "success": true, "group_file": {...}, "shared_count": 2, "failed_count": 0, ... }
→ 403 not a member / not the file owner · 409 already shared with this group

GET /groups/{group_id}/files
→ 200 [ { "group_file_id", "file_name", "file_type", "shared_by": { "name" }, "shared_at", ... } ]
→ 403 for non-members (pending/rejected users get NO access)
```

---

## 5. Complete Request Flows

### 5.1 Group creation → invitation → accept/reject (spec §16)

```
User A (Flutter)                FastAPI backend                    Supabase
      │  POST /groups                │                               │
      ├────────────────────────────►│ verify JWT → user_id           │
      │                             │ insert share_groups ──────────►│
      │                             │ insert member(A, role=OWNER) ─►│
      │◄──── { id, role: OWNER } ───┤                               │
      │                             │                               │
      │  POST /groups/{id}/invite    │                               │
      │   { email: B }               │ verify caller is a MEMBER    │
      ├────────────────────────────►│ verify B exists (by email)     │
      │                             │ verify B != A, B not member,   │
      │                             │   no PENDING dup               │
      │                             │ insert group_invitations ─────►│ status=PENDING
      │                             │ insert notifications ─────────►│ "A invited you..."
      │◄──── "Invitation sent" ─────┤                               │
      │                             │                               │
      │                    User B (Flutter, maybe later/online)      │
      │                             │  GET /group-invitations        │
      │                             │◄───────────────────────────────┤ PENDING rows
      │                             │──── [invitation card] ────────►│ UI: [Accept][Reject]
      │                             │                               │
      │              ┌── B taps ACCEPT ──────────────────────────┐   │
      │              │  POST /group-invitations/{id}/accept      │   │
      │              │  verify JWT == receiver_id  (else 403)    │   │
      │              │  verify status == PENDING    (else 409)   │   │
      │              │  insert share_group_members(B, MEMBER) ──►│   │
      │              │  update invitation → ACCEPTED ───────────►│   │
      │              │  notify A "B accepted" ──────────────────►│   │
      │              └───────────────────────────────────────────┘   │
      │              ┌── B taps REJECT ──────────────────────────┐   │
      │              │  verify receiver + PENDING (same guards)  │   │
      │              │  update invitation → REJECTED ───────────►│   │
      │              │  (NO row in share_group_members)          │   │
      │              └───────────────────────────────────────────┘   │
```

### 5.2 Group file sharing + access control (spec §6, §7)

```
User A taps "Share File" in Group Details
      │  POST /groups/{group_id}/files { file_id }
      ▼
Backend:
  1. verify A is a MEMBER of the group   ──► 403 if not
  2. verify A is the OWNER of the file   ──► 403 if not (require_owner)
  3. duplicate? (group_id,file_id)       ──► 409 if already shared
  4. INSERT group_files  (association)
  5. fan-out: for each current member → INSERT file_shares row
     (tagged with group_id, includes E2E recipient_key when encrypted)
      ▼
Member B opens the file (GET /files/{id}/view | /download | /raw ...):
  permission_service.get_user_file_permission(B, file):
     B is documents owner?            → owner rights
     else active file_shares row?     → that role (viewer/editor)
     else group_files ⋈ share_group_members contains B?
         YES → role from group_files (viewer/editor, allow_download)
         NO  → 403
  PENDING invitation → B is NOT in share_group_members → 403   (NO FILE ACCESS)
  REJECTED           → same                                    (NO FILE ACCESS)
  member removed later → membership row gone AND file_shares
                         rows tagged with the group are revoked → 403
```

Access decision table (server-side):

| Situation | `share_group_members`? | `group_files`? | Access |
|---|---|---|---|
| Accepted member | yes | yes | **ALLOW** |
| Pending invitation | no | yes | DENY (403) |
| Rejected invitation | no | yes | DENY (403) |
| Not related at all | no | maybe | DENY (403) |
| Direct share (non-group) | — | — | allowed via `file_shares` (unchanged) |
| Removed from group | no | yes | DENY (group rows + fan-out shares revoked) |

---

## 6. Flutter Architecture (spec §14)

State management: **Riverpod `StateNotifier`** (the project's existing pattern).
Models live in `shared/models`, features under `features/sharing`.

```
frontend/lib/
 ├── shared/models/group_model.dart          [MODIFIED] ShareGroup(+role,fileCount),
 │                                            GroupMember(+role), ShareGroupDetail(+owner/myRole),
 │                                            NEW: GroupInvitation, GroupFile
 ├── features/sharing/
 │    ├── providers/groups_provider.dart     [MODIFIED] groupsProvider (existing),
 │                                            groupDetailProvider(+inviteMember),
 │                                            NEW groupFilesProvider, groupInvitationsProvider
 │    ├── providers/sharing_provider.dart    [MODIFIED] shareWithGroup → POST /groups/{id}/files
 │    ├── screens/groups_screen.dart         [MODIFIED] uses GroupCard widget, opens the
 │                                            details screen, invitations button with pending badge
 │    ├── screens/group_details_screen.dart  [NEW] §9 screen: members + roles, shared files,
 │                                            [Add Member] (any member) + [Share File],
 │                                            Leave Group (non-owners)
 │    ├── screens/group_invitations_screen.dart [NEW] §10 screen: Accept/Reject cards
 │    ├── widgets/group_card.dart            [NEW] extracted card
 │    ├── widgets/member_list.dart           [NEW] member rows + Owner/Member chips
 │    └── widgets/invitation_card.dart       [NEW] invitation card with buttons
 ├── features/notifications/screens/notifications_screen.dart [MODIFIED]
 │       tapping a "group_invited" notification opens /groups/invitations
 └── app.dart                                [MODIFIED] routes /groups/invitations, /groups/:id
```

Navigation:

* Sharing → **Groups** tab (or side menu → Groups) → **My Groups**
* AppBar ✉ badge → `/groups/invitations` (pending count)
* Tap group → `/groups/{id}` (details screen)
* Create Group → bottom sheet (existing UX, unchanged)

---

## 7. Backend Structure (spec §15) — new vs modified

```
backend/
 ├── supabase/migrations/007_group_invitations.sql   [NEW] tables/columns/indexes/RLS
 ├── app/
 │    ├── main.py                                    [MODIFIED] +1 router registration
 │    ├── file_sharing/
 │    │    ├── groups_router.py                      [MODIFIED] +invite/+members GET/+files GET·POST
 │    │    └── group_invitations_router.py           [NEW] GET/accept/reject endpoints
 │    └── services/
 │         ├── group_service.py                      [MODIFIED] invitation logic, membership gates,
 │         │                                         roles, group files, get_user_groups for members
 │         ├── permission_service.py                 [MODIFIED] group-based access fallback
 │         ├── sharing_service.py                    [MODIFIED] share_file(..., group_id=) tagging
 │         └── notification_service.py               [MODIFIED] notify_group_invited/responded
```

Nothing was duplicated: JWT auth (`middleware/auth_guard.py`), DB client
(`database.py`), storage, watermarking, encryption and the existing share flow
were all **reused** — group sharing fans out through the existing `share_file()`,
so E2E-encrypted files keep working exactly as before.

### Security checklist (spec §12) and where it is enforced

| Protection | Where |
|---|---|
| Every group API authenticated | `Depends(get_current_user)` on every route |
| Never trust client `user_id`/`group_id`/`file_id` | IDs come from JWT + DB lookups only |
| Modify URL to open another group | `_require_membership()` in group_service (403) |
| Duplicate memberships | unique `(group_id, user_id)` + explicit checks |
| Duplicate pending invitations | unique partial index + pre-check (409) |
| Inviting existing member | 409 in `invite_member` |
| Self-invitation | 400 in `invite_member` |
| Non-member inviting (pending/rejected/outsider) | membership check in `invite_member` (403) |
| Removing members / leaving | rules in `remove_member_from_group`: any member removes another member, self-leave allowed, owner protected (403/400) |
| Accepting someone else's invitation | receiver check (403) in `respond_to_invitation` |
| Reusing accepted/rejected invitation | `status == 'PENDING'` guard (409) |
| Files from groups you don't belong to | membership gate + `group_files ⋈ members` in permission_service |
| Sharing someone else's file to a group | `require_owner()` (403) |

---

## 8. MySQL-equivalent SQL

The live project uses Supabase/PostgreSQL. For a MySQL report/deployment the
same design translates to:

```sql
CREATE TABLE groups (
    group_id    CHAR(36) PRIMARY KEY,
    group_name  VARCHAR(100) NOT NULL,
    description TEXT,
    created_by  CHAR(36) NOT NULL,
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (created_by) REFERENCES users(user_id),
    INDEX idx_groups_created_by (created_by)
);

CREATE TABLE group_members (
    member_id  CHAR(36) PRIMARY KEY,
    group_id   CHAR(36) NOT NULL,
    user_id    CHAR(36) NOT NULL,
    role       ENUM('OWNER','MEMBER') NOT NULL DEFAULT 'MEMBER',
    joined_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_member (group_id, user_id),
    INDEX idx_gm_user (user_id),
    FOREIGN KEY (group_id) REFERENCES groups(group_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id)  REFERENCES users(user_id)  ON DELETE CASCADE
);

CREATE TABLE group_invitations (
    invitation_id CHAR(36) PRIMARY KEY,
    group_id      CHAR(36) NOT NULL,
    sender_id     CHAR(36) NOT NULL,
    receiver_id   CHAR(36) NOT NULL,
    status        ENUM('PENDING','ACCEPTED','REJECTED') NOT NULL DEFAULT 'PENDING',
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    responded_at  TIMESTAMP NULL,
    INDEX idx_gi_receiver (receiver_id),
    INDEX idx_gi_group (group_id),
    INDEX idx_gi_status (status),
    FOREIGN KEY (group_id)    REFERENCES groups(group_id) ON DELETE CASCADE,
    FOREIGN KEY (sender_id)   REFERENCES users(user_id)   ON DELETE CASCADE,
    FOREIGN KEY (receiver_id) REFERENCES users(user_id)   ON DELETE CASCADE
);
-- one PENDING invitation per user+group:
ALTER TABLE group_invitations ADD UNIQUE KEY uq_pending (group_id, receiver_id, status);

CREATE TABLE group_files (
    group_file_id  CHAR(36) PRIMARY KEY,
    group_id       CHAR(36) NOT NULL,
    file_id        CHAR(36) NOT NULL,
    shared_by      CHAR(36) NOT NULL,
    shared_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_group_file (group_id, file_id),
    INDEX idx_gf_file (file_id),
    FOREIGN KEY (group_id) REFERENCES groups(group_id) ON DELETE CASCADE,
    FOREIGN KEY (file_id)  REFERENCES documents(document_id) ON DELETE CASCADE,
    FOREIGN KEY (shared_by) REFERENCES users(user_id)
);
```

(In this repo the group table is named `share_groups` — same shape, plus
`icon`, `color`, `updated_at`.)

---

## 9. How to run / test the feature

```bash
# 1. Run migration 007 in the Supabase SQL editor (required!), then:
cd backend && venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000

# 2. Frontend
cd frontend && flutter run -d web-server --web-port=3000 --web-hostname=127.0.0.1
```

Automated tests: `cd frontend && flutter test`
(`group_sharing_test.dart` covers the models + Accept/Reject card behaviour).

Manual smoke path: sign in as **user A** → Sharing → Groups → Create Group →
Add Member (enter **user B's** email) → sign in as **user B** → mail badge /
Notifications → Accept → open the group → A shares a file → B opens it →
repeat with Reject to confirm B stays out.
