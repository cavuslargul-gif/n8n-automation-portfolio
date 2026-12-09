# 11 – Retail: AI Customer Inquiry Routing

## Use Case
Automatically categorizes incoming customer inquiries for a craft/trade business using AI and routes them by email to the right department — replacing manual sorting and forwarding of requests.

## Workflow
Webhook (Form Submission) → Normalize Fields → Request-ID (Hash, Crypto) → Duplicate Check (Data Table, `rowNotExists`) → AI Categorization (Groq / Basic LLM Chain) → Category Fallback (Set Node) → Target Address Mapping → Gmail (Internal Notification) + Audit Log (Data Table) → Dedupe Key Saved

<img width="791" height="633" alt="image" src="https://github.com/user-attachments/assets/b3f2e87f-5a0b-48f8-8976-ba1b6af1872a" />

*Screenshot: v1. The node layout is unchanged; model and sticky note text have since been updated.*

## How it was built
- **Webhook** receives POST requests simulating the website contact form (name, email, message, source) — designed to later also accept real inbound email as an additional trigger
- **Set node** normalizes incoming fields to a consistent shape: name, email, nachricht (message), quelle (source)
- **Crypto node** hashes name+email+message (SHA256) as a fallback idempotency key, used only when the client doesn't supply its own `request_id`
- **Data Table** (`rowNotExists`) checks a dedicated dedupe table for that key — if it's already there (e.g. a webhook retry from the sender), the item is dropped here and nothing downstream runs: no duplicate task, no duplicate email
- **Basic LLM Chain** (Groq, `openai/gpt-oss-120b`, temperature 0) classifies the message into one of four categories: Angebot (quote request), Terminanfrage (appointment request), Reklamation (complaint), Sonstiges (other), with "Unklar" (unclear) allowed as a rare fifth answer. The system prompt contains a precedence rule for messages that mix dissatisfaction with a request: what the business has to do next decides, not the tone (fix a defect in completed work or an invoice → Reklamation; new or changed quote → Angebot; new or moved appointment → Terminanfrage; dissatisfaction without such a request → Reklamation)
- **Set node** parses the model's raw answer and falls back to "Sonstiges" if it isn't one of the expected answers — a safety net against unexpected model output (it also covers an empty model answer, which occurred once in testing). The same node sets a `dringend` (urgent) flag from a fixed keyword list (water damage, burst pipe, gas smell, power outage, heating failure, "Notfall", "dringend" and similar), deterministic and independent of the model
- **Set node** maps each category to a fixed target mailbox (in testing: one test mailbox with a plus-alias per category, e.g. `testpostfach+angebot@example.com`); "Unklar" goes to the Sonstiges mailbox
- **Gmail** sends the inquiry, including sender details, to the matched department mailbox; urgent inquiries get "DRINGEND –" in front of the subject line, whatever the category
- **Data Table** writes an audit log entry per classification (timestamp, workflow name, message, category, model, status) — documents every AI decision for traceability
- **Data Table insert** saves the dedupe key only *after* the audit log write succeeds — if something fails earlier in the chain, the item is more likely to be safely reprocessed than silently lost
- Connected to a central error-handler workflow via Error Trigger Node — errors are logged automatically, active only on production executions

## How it works
1. A customer inquiry arrives via the webhook (currently simulating the website form)
2. Name, email, message, and source are normalized into a consistent format
3. A request ID is determined (client-supplied, or a hash of the message content) and checked against previously processed requests
4. If it's a duplicate, processing stops right there — no AI call, no email, no new log entry
5. Otherwise, the AI model classifies the message into one of four categories ("Unklar" as a rare exception), and a keyword check flags urgent cases independently of the model
6. If the model's answer isn't one of the expected values, it defaults to "Sonstiges" instead of failing
7. The category is mapped to a fixed department mailbox and an internal notification email is sent, with "DRINGEND –" in the subject for urgent cases
8. The classification is logged to a data table, then the dedupe key is saved

**Note:** Currently triggered via a test webhook with simulated form data — built to later also accept real inbound email as an additional trigger, without changing the categorization or dedupe logic.

**Idempotency, verified:** Sending the identical request twice through the real webhook trigger produced exactly one processed case — the second attempt stopped cleanly at the duplicate check, with no second email and no second audit log row.

Classification accuracy is measured separately in eval suite 11b (below) — the fallback to "Sonstiges" is about not crashing on an unexpected model response, not a substitute for knowing the accuracy of the expected ones.

**Known limitation:** The "Sonstiges" fallback and this workflow's coupling to the central error handler (13) cover different failures — the fallback absorbs an unexpected-but-valid model response, the error handler catches what actually crashes (e.g. an API outage). For the latter, workflow 13b can replay by re-triggering the workflow, but since this one is webhook-triggered, the original payload isn't stored anywhere the Error Trigger can see — the specific customer inquiry that failed can't be reconstructed, only re-submitted by the sender. The audit log does not store the urgency flag yet (it would need an extra column).

**Tested against malformed input:** Two real production tests. First, a fully empty webhook body (`{}`) — every field normalized to an empty string, the model classified the empty message as "Sonstiges", and the run completed end-to-end with no crash. That case's dedupe key is a hash of three empty strings, so a second genuinely-empty submission would be flagged as a duplicate of the first — a synthetic-test artifact, not a realistic one, since real traffic always carries either an explicit `request_id` or actual contact data. To confirm that directly, a second test sent a realistic partial payload (explicit `request_id`, a name, but empty email/message) twice: the first run processed normally using the real `request_id` as the dedupe key (not a content hash); the second, identical request was stopped cleanly at the duplicate check with zero items — no second email, no second audit log row, exactly like the original idempotency test above.

## Nodes & Tools
- n8n Webhook
- n8n Set / Edit Fields
- n8n Crypto (SHA256 hash)
- n8n Data Table (dedupe check + audit log)
- n8n Basic LLM Chain
- Groq Chat Model (`openai/gpt-oss-120b`)
- Gmail (OAuth2)

## Background
Built for craft/trade businesses that receive customer inquiries through multiple channels and currently sort them manually. AI classification removes that first triage step, and the audit log documents every AI decision. The "Sonstiges" fallback only catches invalid model answers: a confidently wrong category still lands in the wrong mailbox (measured in eval suite 11b below). That is why urgent cases are flagged by a separate keyword check that doesn't depend on the model. Pure routing workflow: no automatic replies to customers, no AI-generated responses sent externally — only internal notification.

# Eval Suite (11b)

The four-category classification step is covered by a separate evaluation workflow (`11b-eval-suite.json`), mirroring eval suite 09b's methodology: instead of assuming the classifier works, it measures how well it works.

**In short:** On 15 emails it had never seen, the current setup (prompt v3, `openai/gpt-oss-120b`) classified all 15 correctly in one run (57/59 overall). The smaller `gpt-oss-20b` scored 80–87% on the same emails in two runs. With the 20b model, the self-written cases scored 100% but the never-seen ones only 80–87%: the same person wrote the rule and those cases, so self-written cases flatter the result. Urgent cases are flagged by a keyword check that doesn't depend on the model: all 5 fresh urgent cases were flagged.

**Setup:** Manual Trigger → n8n Data Table (labeled test cases) → Basic LLM Chain (same system prompt and model as the production workflow, temperature 0, batches of 5 with a 45 s pause to stay within Groq's free-tier limit of 8,000 tokens per minute) → automated comparison against the expected category → results written back to the data table (model answer, correct yes/no, status). The keyword-based urgency flag is computed in the same run.

<img width="718" height="628" alt="image" src="https://github.com/user-attachments/assets/c618ba4e-e473-4d9e-8df6-bb0249b9c822" />

*Screenshot: v1. The node layout is unchanged; model, test set and sticky note text have since been updated (results below).*

**Test data** ([`11b-testcases.json`](11b-testcases.json), all mock data):

| IDs | Cases | Written by | Purpose |
|---|---|---|---|
| 1–25 | 25 | me | v1 baseline, including five deliberately hard cases |
| 26–29 | 4 | me, together with the v2 rule | check that the rule doesn't overcorrect |
| 30–44 | 15 | an AI subagent with no access to the prompt or the test set | realistic, unstructured emails (long, irony, forwards, signatures); the writer also flagged ambiguous cases |
| 45–59 | 15 | a second context-free subagent, after the urgency keywords were fixed | as above, plus 5 urgent cases labeled urgent / not urgent |

Labels of cases 30–59 come from the subagents that wrote them and were not changed.

**Iterations:**

| Version | Change (v1–v3.1 with `gpt-oss-20b`) | Result |
|---|---|---|
| v1 | four categories, default temperature | first run 25/25; repeated runs dropped to 23/25. Cases 21 and 22 (complaint plus request) went to *Reklamation* |
| v2 | temperature 0, precedence rule, 4 more cases | 29/29 in three runs; first independent set (30–44): 13/15 |
| v3 | "Unklar" as a rare fifth answer, keyword-based urgency flag | see below |
| v3.1 | "Unklar" with concrete conditions, **rejected** | Criteria fixed before the run: at most 2 "Unklar" on the 21 clear independent emails ✓; no confident wrong answer on the 9 ambiguous ones ✗ (case 42); known cases stay at 29/29 ✗ (the emoji "👍" became "Unklar"). Reverted to v3. |
| v3 + 120b | only the model switched to `openai/gpt-oss-120b` | one run: 57/59, never-seen emails 15/15 (see below) |

**v3 results** (identical prompt and settings; the 20b model twice, the 120b model once):

| Subset | 20b, run 565 | 20b, run 567 | **120b, run 568** |
|---|---|---|---|
| Self-written cases 1–29 | 100% | 100% | 96.6% (1) |
| Independent set 1 (30–44) | 93.3% | 86.7% | 93.3% |
| **Independent set 2 (45–59), never seen before** | **86.7%** | **80.0%** | **100%** |
| All 59 | 94.9% | 91.5% | 96.6% |
| Urgent cases flagged (set 2) | 5/5, 1 false alarm in 10 | same | same (deterministic) |

(1) "👍" was answered as "Unklar", which the production workflow routes to the Sonstiges mailbox, the expected destination.

With only 15 fresh cases the uncertainty is large: 12–13 out of 15 is compatible with a true accuracy of roughly 55–96%, and 15 out of 15 with roughly 80–100% (95% Wilson interval).

**What the misses show:**
- With the 20b model, most misses go to *Reklamation*: emergency repair requests (45: heating completely off, 58: burst pipe) are read as complaints about the business's own work. Two internship requests (32, 59) went to *Angebot* in some runs.
- Case 42 (a neighbour, not a customer, complains about a parked company van) is caused by the rule itself: step 4 sends dissatisfaction without a request to *Reklamation*. Whether non-customer complaints belong there is a business decision, not a model question.
- **Temperature 0 does not make the 20b model deterministic.** The 29 short cases gave identical results in three runs, but on the longer emails cases 32 and 58 flipped between two runs with identical settings. One run is not a measurement, which is why the results above are a range.
- "Unklar" was never chosen in v3 (0 of 59). The attempt to make it trigger (v3.1) put it in the wrong places and missed the case it was meant for. With this model, "unclear → human" doesn't work through the prompt alone.
- The keyword flag caught all 5 urgent fresh cases, 2 of them only because the sender wrote "dringend". Phrases like "Rohr geplatzt" or "Gasheizung … ist ausgefallen" aren't covered, and negation ("nix Dringendes") causes a false alarm.

**Larger model:** Switching only the model to `openai/gpt-oss-120b` (same prompt, same free-tier limits on Groq) removed all four model errors on the independent emails (32, 45, 58, 59) in one run. What remains is case 42, which the rule itself causes, and "👍" answered as "Unklar". Both workflows now use the 120b model. This is a single run: given the run-to-run variance seen with the 20b model, 15/15 is a strong sign, not proof.

**Next steps (not built):**
- Detect uncertainty from outside instead of asking the model: classify twice (two prompts or two models) and send disagreements to a person.
- Extend the keyword list (burst pipe, heating failure with words in between) and handle negation, then test with fresh, independently written emails, not the ones above.
- Business decisions: where non-customer complaints go; store the urgency flag in the audit log.
