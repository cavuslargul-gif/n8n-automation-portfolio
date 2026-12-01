# 16 – Crafts: Lead Intake with Consent Check and Tamper-Evident Audit Log

## Use Case
A small trade business (heating, electrical, plumbing) gets leads through its website contact form. Two things must hold before any automation (callback, scheduling, AI triage) is built on top: **without privacy consent nothing is stored**, and **every lead that is stored can later be proven unaltered** — for example when a customer asks under GDPR what was recorded and when. n8n's own logs can't do the second part: they are application logs, and audit-log streaming is an Enterprise feature.

This is slice 1 of a larger design (form → consent → audit log). Classification, voice callback and calendar booking are planned to attach to the `form_submitted` event later; they are **not** built.

## Workflow
Webhook (Header Auth) → Validate & Normalize (Code) → Consent given? (IF) → Pseudonymize (Crypto, HMAC-SHA256) → Write event (Postgres) → 201 / 400 / 500

## Architecture

```
contact form ──POST + X-Lead-Token──▶ n8n webhook
                                        │
                              validate, phone → E.164,
                              tenant from instance env,
                              IP truncated
                                        │
                     no consent / invalid ──▶ 400, nothing stored
                                        │
                         HMAC(phone or e-mail) = lead_ref   (key lives in an n8n credential, never in the DB)
                                        │
                   Postgres: INSERT only ──▶ trigger chains row_hash = sha256(prev_hash ‖ row)
                                        │      per tenant; UPDATE/DELETE raise an exception
                                        ▼
                                201 {event_id}
```

- **One n8n instance per business** (tenant). The tenant id comes from the instance's environment (`TENANT_ID`), never from the request.
- **No plaintext contact data in the database.** `lead_ref` is an HMAC of the phone number (or e-mail). A plain SHA-256 of a phone number can be brute-forced in minutes; an HMAC can't without the key.
- **Append-only, twice:** the DB role `n8n_app` only has `SELECT, INSERT`, and a trigger blocks `UPDATE`/`DELETE` even for a superuser.
- **Hash chain per tenant:** each row stores the hash of the previous row. If someone bypasses the trigger and edits a row, `lead_audit_verify()` names the exact event.
- **Successful executions are not saved** (`EXECUTIONS_DATA_SAVE_ON_SUCCESS=none`), because n8n's execution history would otherwise hold the phone number in plaintext. Failed ones are kept 48 h for debugging.

Design decisions and their reasons: [`DECISIONS.md`](DECISIONS.md) (German).

## Files

| File | What |
|---|---|
| `16-lead-intake-audit-log.json` | n8n workflow |
| `schema.sql` | Table, hash-chain trigger, immutability trigger, `lead_audit_verify()`, role grants |
| `schema-tamper-test.sql` | Proves the chain and the append-only rule (demo below) |
| `test-lead-intake.sh` | Runs all webhook test cases automatically (bash, curl, jq; psql optional) |
| `instance.env.example` | Per-instance environment template, placeholders only |

## Test cases

`test-lead-intake.sh` against a local n8n 3.4.1 (Docker) + Postgres 16, with mock data:

| # | Input | Expected | Result |
|---|---|---|---|
| 1 | Complete lead, privacy opt-in | 201 + `event_id` | ✅ |
| 2 | `opt_in_privacy: false` | 400 `privacy_consent_required`, **no row** | ✅ |
| 3 | Neither phone nor e-mail | 400 `phone_or_email_required` | ✅ |
| 4 | `consent_version` missing | 400 `consent_version_required` | ✅ |
| 5 | Body contains a foreign `tenant_id` | stored under the instance tenant | ✅ |
| 6 | Same number twice | same `lead_ref` | ✅ |
| 7 | Different number | different `lead_ref` | ✅ |
| 8 | Postgres unreachable | 500 via error output | ✅ (opt-in: `RUN_DB_DOWN=1`) |
| 9 | No auth header | 403, no row | ✅ |
| 10 | Wrong token | 403 | ✅ |
| 11 | `0170 …` vs `+49 170 …` | same `lead_ref` (E.164) | ✅ |
| 12 | Phone field is text | 400 `phone_invalid` | ✅ |
| – | Privacy checks | no plaintext phone/e-mail in DB; every `lead_ref` is 64-char hex | ✅ |

Result: **17 PASS, 0 FAIL, 0 SKIP.** As a control, the same script against the *first* version of this workflow gave 7 FAIL — it accepted requests without a token, stored an event under a tenant taken from the request body, and produced two different `lead_ref`s for the same number in two notations. Cases 9–12 exist because of exactly those gaps — found in a review of the first version and fixed here.

```bash
WEBHOOK_URL=http://localhost:5678/webhook/lead-intake \
LEAD_TOKEN=<header-auth value> \
PG_URL=postgresql://reader@localhost/handwerk_dev TENANT_ID=betrieb-a \
./test-lead-intake.sh
```

Without `PG_URL` the script still checks every HTTP response; the database checks are reported as SKIP, not as PASS.

## Hash-chain demo

Output of `schema-tamper-test.sql` (real run, mock data):

```
 event_id | tenant_id |   event_type   |  prev_hash   |   row_hash
----------+-----------+----------------+--------------+--------------
        1 | betrieb-a | form_submitted | 000000000000 | 1dab2b8bbb4b
        2 | betrieb-a | call_initiated | 1dab2b8bbb4b | b68b346b456a
        3 | betrieb-b | form_submitted | 000000000000 | bbf607a6116e

UPDATE lead_audit_event SET event_type = 'manipuliert' WHERE event_id = 1;
ERROR:  lead_audit_event ist append-only (UPDATE nicht erlaubt)

-- as superuser, trigger disabled, row 1 edited anyway:
SELECT * FROM lead_audit_verify('betrieb-a');
 event_id |                    status
----------+----------------------------------------------
        1 | BRUCH: Zeileninhalt nachtraeglich veraendert
```

Row 2 carries row 1's hash; each tenant's chain starts at `000…`. An empty table reports `LEER` ("empty"), not `OK` — "no entries" and "entries intact" must not look the same in an audit log (a bug I found while testing the first version).

## Setup
1. Run `schema.sql` in Postgres, then the commented role block at its end (choose your own password).
2. Import the workflow. Create and select three credentials: **Header Auth** on "Formular-Eingang", **Crypto** (HMAC secret, `openssl rand -hex 32`) on "Lead pseudonymisieren", **Postgres** (role `n8n_app`) on "Event protokollieren".
3. Set `TENANT_ID` in the instance environment (see `instance.env.example`) and publish.

## Honest scope
- **All data here is mock data.** Tenant names, phone numbers and e-mails are placeholders; no real customer has used this.
- The first version ran on a self-hosted VPS (manual test cases 1–8). The hardened version was tested locally only.
- Phone numbers without a country code are assumed to be German.
- `N8N_BLOCK_ENV_ACCESS_IN_NODE=false` is needed for `$env.TENANT_ID`. That's acceptable only because no business gets an n8n login; otherwise the tenant id would move into a credential.
- No error workflow and no alerting yet; no AI step yet.

## Nodes & Tools
- n8n Webhook (Header Auth)
- n8n Code
- n8n IF
- n8n Crypto (HMAC-SHA256)
- n8n Postgres
- n8n Respond to Webhook
- PostgreSQL (pgcrypto, PL/pgSQL triggers)
