# 97 – Compliance: Backup Check

## Use Case
Sends a short status email about last night's backup every morning.

## Workflow
Schedule (daily, 8 am) → HTTP Request (status) → Gmail (report)

## Setup
Import the workflow from `C:\Users\mkessler\Desktop\exports\97-compliance-backup-check.json`.

## Tools
- n8n Schedule Trigger
- n8n HTTP Request
- Gmail
