# 11 – Retail: AI Customer Inquiry Routing

## Use Case
Automatically categorizes incoming customer inquiries for a craft/trade business using AI and routes them by email to the right department — replacing manual sorting and forwarding of requests.

## Workflow
Webhook (Form Submission) → Normalize Fields → Request-ID (Hash, Crypto) → Duplicate Check (Data Table, `rowNotExists`) → AI Categorization (Groq / Basic LLM Chain) → Category Fallback (Set Node) → Target Address Mapping → Gmail (Internal Notification) + Audit Log (Data Table) → Dedupe Key Saved

<img width="791" height="633" alt="image" src="https://github.com/user-attachments/assets/b3f2e87f-5a0b-48f8-8976-ba1b6af1872a" />

## How it was built
- **Webhook** receives POST requests simulating the website contact form (name, email, message, source) — designed to later also accept real inbound email as an additional trigger
- **Set node** normalizes incoming fields to a consistent shape: name, email, nachricht (message), quelle (source)
- **Crypto node** hashes name+email+message (SHA256) as a fallback idempotency key, used only when the client doesn't supply its own `request_id`
- **Data Table** (`rowNotExists`) checks a dedicated dedupe table for that key — if it's already there (e.g. a webhook retry from the sender), the item is dropped here and nothing downstream runs: no duplicate task, no duplicate email
- **Basic LLM Chain** (Groq, `openai/gpt-oss-20b`) classifies the message into exactly one of four categories: Angebot (quote request), Terminanfrage (appointment request), Reklamation (complaint), Sonstiges (other)
- **Set node** parses the model's raw answer and falls back to "Sonstiges" if the response doesn't match one of the four expected categories — a safety net against unexpected model output
- **Set node** maps each category to a fixed target mailbox (in testing: one test mailbox with a plus-alias per category, e.g. `testpostfach+angebot@example.com`)
- **Gmail** sends the inquiry, including sender details, to the matched department mailbox
- **Data Table** writes an audit log entry per classification (timestamp, workflow name, message, category, model, status) — documents every AI decision for traceability
- **Data Table insert** saves the dedupe key only *after* the audit log write succeeds — if something fails earlier in the chain, the item is more likely to be safely reprocessed than silently lost
- Connected to a central error-handler workflow via Error Trigger Node — errors are logged automatically, active only on production executions

## How it works
1. A customer inquiry arrives via the webhook (currently simulating the website form)
2. Name, email, message, and source are normalized into a consistent format
3. A request ID is determined (client-supplied, or a hash of the message content) and checked against previously processed requests
4. If it's a duplicate, processing stops right there — no AI call, no email, no new log entry
5. Otherwise, the AI model classifies the message into one of four categories
6. If the model's answer doesn't match an expected category, it defaults to "Sonstiges" instead of failing
7. The category is mapped to a fixed department mailbox and an internal notification email is sent
8. The classification is logged to a data table, then the dedupe key is saved

**Note:** Currently triggered via a test webhook with simulated form data — built to later also accept real inbound email as an additional trigger, without changing the categorization or dedupe logic.

**Idempotency, verified:** Sending the identical request twice through the real webhook trigger produced exactly one processed case — the second attempt stopped cleanly at the duplicate check, with no second email and no second audit log row.

Classification accuracy is measured separately in eval suite 11b (below) — the fallback to "Sonstiges" is about not crashing on an unexpected model response, not a substitute for knowing the accuracy of the expected ones.

**Known limitation:** The "Sonstiges" fallback and this workflow's coupling to the central error handler (13) cover different failures — the fallback absorbs an unexpected-but-valid model response, the error handler catches what actually crashes (e.g. an API outage). For the latter, workflow 13b can replay by re-triggering the workflow, but since this one is webhook-triggered, the original payload isn't stored anywhere the Error Trigger can see — the specific customer inquiry that failed can't be reconstructed, only re-submitted by the sender.

**Tested against malformed input:** Two real production tests. First, a fully empty webhook body (`{}`) — every field normalized to an empty string, the model classified the empty message as "Sonstiges", and the run completed end-to-end with no crash. That case's dedupe key is a hash of three empty strings, so a second genuinely-empty submission would be flagged as a duplicate of the first — a synthetic-test artifact, not a realistic one, since real traffic always carries either an explicit `request_id` or actual contact data. To confirm that directly, a second test sent a realistic partial payload (explicit `request_id`, a name, but empty email/message) twice: the first run processed normally using the real `request_id` as the dedupe key (not a content hash); the second, identical request was stopped cleanly at the duplicate check with zero items — no second email, no second audit log row, exactly like the original idempotency test above.

## Nodes & Tools
- n8n Webhook
- n8n Set / Edit Fields
- n8n Crypto (SHA256 hash)
- n8n Data Table (dedupe check + audit log)
- n8n Basic LLM Chain
- Groq Chat Model (`openai/gpt-oss-20b`)
- Gmail (OAuth2)

## Background
Built for craft/trade businesses that receive customer inquiries through multiple channels and currently sort them manually. AI classification removes that first triage step, while the fallback to "Sonstiges" and the audit log keep the system honest about uncertain cases instead of silently misrouting them. Pure routing workflow: no automatic replies to customers, no AI-generated responses sent externally — only internal notification.

# Eval Suite (11b)

The four-category classification step is covered by a separate evaluation workflow (`11b-eval-suite.json`), mirroring eval suite 09b's methodology: instead of assuming the classifier works, it measures how well it works.

**Setup:** Manual Trigger → n8n Data Table (25 labeled test cases) → Basic LLM Chain (same system prompt and model as the production workflow) → automated comparison against the expected category → results written back to the data table (model answer, correct yes/no, status).

<img width="718" height="628" alt="image" src="https://github.com/user-attachments/assets/c618ba4e-e473-4d9e-8df6-bb0249b9c822" />

**Test set design:** 25 German craft-business inquiries across all four categories, deliberately including five hard cases — a price renegotiation phrased as a complaint but still a quote request, a missed appointment framed as a request for a new one rather than a complaint, a very short message, an emoji-only message, and a billing complaint that mentions price but isn't a quote request.

**Results (v1):**
- First run: 25/25 correct = **100%**, measured with `openai/gpt-oss-20b` via Groq, including all five deliberately hard cases.
- Repeated runs on the same test set did not hold that result. The latest run: **23/25 = 92%**. Both misses are hard cases, and both went to *Reklamation* (complaint):

| ID | Inquiry (German original) | Expected | Model |
|---|---|---|---|
| 21 | „Das Angebot, das wir letzte Woche bekommen haben, war leider zu teuer - können Sie da nochmal ran?“ | Angebot | Reklamation |
| 22 | „Der Handwerker kam nicht zum vereinbarten Termin, bitte neuen Termin ausmachen.“ | Terminanfrage | Reklamation |

**What the misses show:** Both messages carry a complaint and a request at the same time. The model follows the negative wording ("leider zu teuer", "kam nicht") and picks complaint. The labels themselves are debatable: case 22 could reasonably be read as a complaint. What is missing is a business rule for which category wins when an inquiry mixes a complaint with a request. That rule has to come from the business, not from the model.

**Why one run isn't enough:** The first run scored 100%, later runs didn't. In the exported workflows, the Groq node in both 11 and 11b has no explicit temperature (`options: {}`), so it runs at the default. That is the same setting that caused run-to-run differences in eval suite 09b until it was fixed with `temperature: 0`. It is a likely contributor here too, not yet confirmed.

**Next iteration (v2, planned):**
- Set `temperature: 0` in the production workflow and in the eval suite, then run the full suite repeatedly and report every run, not just one.
- Define the precedence rule for mixed inquiries, write it into the system prompt, and rerun.
- Add test cases with genuinely overlapping categories to find where the classifier actually breaks.
