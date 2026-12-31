# 95 – Retail: Stock Alert

## Use Case
Reports items that fall below their minimum stock level.

## Workflow
Schedule (daily, 6 am) → HTTP Request (stock) → HTTP Request (alert webhook)

## Tools
- n8n Schedule Trigger
- n8n HTTP Request
