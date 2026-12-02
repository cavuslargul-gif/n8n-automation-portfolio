# n8n-Automation-Portfolio
n8n workflow automations covering real business processes — plus reusable compliance and error-handling patterns that apply across all of them

## Start here (2-minute tour)

16 workflows, 8 of them tested against bad input (03, 05, 10, 11, 13, 14, 15, 16), all run on mock data. If you only have two minutes, look at these three:

### 1. Lead intake with consent check and tamper-evident audit log → [16](16-crafts-lead-intake-audit-log)
- **Problem:** A trade business has to prove under GDPR what it stored about a lead, and that nothing was changed afterwards.
- **Result:** No consent, no storage. Every stored lead is pseudonymized (HMAC) and hash-chained in Postgres, so any later edit shows up. An automated test script runs 17 checks (17 pass).

<!-- GIF placeholder: once assets/gifs/16-lead-intake.gif exists, delete this line and the closing marker two lines below
<img src="assets/gifs/16-lead-intake.gif" alt="Lead intake: request without consent rejected, request with consent stored" width="720">
-->

### 2. AI customer inquiry routing → [11](11-retail-ai-customer-inquiry-routing)
- **Problem:** Customer inquiries are sorted and forwarded by hand.
- **Result:** An LLM sorts each inquiry into one of four categories and routes it to the right mailbox. A webhook retry never creates a second email. Classification is measured by an eval suite with 25 labeled cases.

<!-- GIF placeholder: once assets/gifs/11-ai-inquiry-routing.gif exists, delete this line and the closing marker two lines below
<img src="assets/gifs/11-ai-inquiry-routing.gif" alt="AI inquiry routing: inquiry arrives, gets classified, lands in the right mailbox" width="720">
-->

### 3. Heartbeat monitor → [15](15-compliance-heartbeat-monitor)
- **Problem:** A workflow that silently stops running raises no error, so nobody notices.
- **Result:** A daily check alerts when the expected run is missing. Tested against both outcomes: run missing (alert sent) and run present (no alert).

<!-- GIF placeholder: once assets/gifs/15-heartbeat-monitor.gif exists, delete this line and the closing marker two lines below
<img src="assets/gifs/15-heartbeat-monitor.gif" alt="Heartbeat monitor: missing run detected, alert email sent" width="720">
-->

How I judge production readiness, including the gaps: [PRODUCTION-CHECKLIST.md](PRODUCTION-CHECKLIST.md)

## About me
I'm a career changer with a background spanning public administration, 
employment services, retail, education (M.Ed.) and hospitality. 
Each workflow in this portfolio reflects one of those domains — this is not 
a generic tutorial portfolio, every automation solves a problem I've 
encountered in practice.

## Workflows

| # | Domain | Use Case | Tools |
|---|--------|----------|-------|
| 01 | Public Administration | Project request intake | n8n Form, Google Sheets, Gmail |
| 02 | Public Administration | ESF Deadline Reminder | Schedule Trigger, Google Sheets, IF Node, Gmail |
| 03 | Jobcenter | Appointment Routing by Age | n8n Form, IF Node, Gmail |
| 04 | Jobcenter | ALG II Application Intake | n8n Form, Google Sheets, Gmail |
| 05 | AI & Education | AI Learning Request Routing | n8n Form, Basic LLM Chain, Groq Chat Model, Switch Node, Gmail |
| 06a | AI & Education | Enterprise RAG – Document Ingestion | n8n Form Trigger, Default Data Loader, OpenAI Embeddings, Qdrant |
| 06b | AI & Education | Enterprise RAG – Knowledge Chat | n8n Chat Trigger, AI Agent, OpenAI GPT-5, Qdrant |
| 07 | AI & Education | AI Content Generator | n8n Form, OpenAI, Switch Node, Gmail |
| 08 | Hospitality | Hotel Maintenance Manager | n8n Form Trigger, Notion, Slack |
| 09a | Hospitality | Guest Feedback Analysis | n8n Form, Basic LLM Chain, Groq Chat Model, Switch Node, Gmail |
| 09b | Hospitality | Sentiment Eval Suite (for 09) | Manual Trigger, Google Sheets, Basic LLM Chain, Groq Chat Model |
| 10 | Retail | Dunning Management with Admin Overview | Schedule Trigger, Google Calendar, n8n Data Table, Aggregate, Merge, Gmail, Google Tasks |
| 11 | Retail | AI Customer Inquiry Routing | n8n Webhook, Crypto, n8n Data Table, Basic LLM Chain, Groq Chat Model, Set, Gmail |
| 11b | Retail | Categorization Eval Suite (for 11) | Manual Trigger, n8n Data Table, Basic LLM Chain, Groq Chat Model |

## Cross-Domain: Compliance & Error Handling

Workflows that don't belong to one specific domain — they sit underneath or alongside the domain workflows above.

| # | Topic | Use Case | Tools |
|---|-------|----------|-------|
| 12 | Compliance & Error Handling | Dunning Approval with Human-in-the-Loop and Audit Trail | Schedule Trigger, n8n Data Table, Gmail Send-and-Wait, IF Node, Set |
| 13 | Compliance & Error Handling | Central Error Handler with Audit Log | n8n Error Trigger, n8n Data Table |
| 13b | Compliance & Error Handling | Dead-Letter Queue Replay (for 13) | Manual Trigger, n8n Data Table, Execute Workflow, Loop (Split in Batches) |
| 14a/14b | Compliance & Error Handling | Error Handling Main/Sub Pattern | Schedule Trigger, Set, Stop and Error, Error Trigger |
| 15 | Compliance & Error Handling | Heartbeat Monitor for Daily Admin Run | Schedule Trigger, n8n Data Table, Set, Merge, Code, IF Node, Gmail |
| 16 | Compliance & Data Protection | Lead Intake with Consent Check and Tamper-Evident Audit Log (Postgres hash chain, HMAC pseudonymization, automated test script) | n8n Webhook (Header Auth), Code, IF Node, Crypto, Postgres |

**Note on error handling:** Workflows 13 and 14 cover error handling in depth — a central audit-log 
handler (13) and an alternative Main/Sub extraction pattern (14). Workflows 05, 07 and the 09 eval 
suite (09b) additionally implement inline continue-on-error handling with dedicated notification 
emails for that specific use case.

## Methodology: Worksheets & Checklists

The [`worksheets/`](worksheets) folder holds the methodology behind these workflows — project 
lifecycle, AI-node error handling, logging/observability architecture, and rollout checklists, 
written up as standalone, reusable reference documents rather than left implicit in the workflow 
JSONs.
