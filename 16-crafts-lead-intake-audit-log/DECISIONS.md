# Entscheidungen & Testprotokoll

Bereinigter Auszug aus dem privaten Projektdokument (Stand Original: 2026-08, geprüft gegen n8n 2.36.x; Härtung: 2026-12, getestet auf n8n 3.4.1). Infrastruktur-Details, Zugangsdaten und Geschäftsplanung sind entfernt.

---

## Architekturentscheidungen

| # | Entscheidung | Warum |
|---|---|---|
| A1 | Ein VPS, **ein n8n-Container pro Betrieb**. Eine Postgres, darin eine DB pro Betrieb. Reverse Proxy davor. | Isolation, gestaffelte Updates, Setup in Minuten |
| A2 | **Umzugsfähig bauen**: eigenes Compose-File pro Betrieb, keine geteilten Volumes außer dem Proxy | Umzug später = `pg_dump` + Compose |
| A8 | **Audit-Log selbst bauen**, append-only + Hash-Kette pro Mandant | n8n-Logging ist nur Application-Log; Log Streaming gibt es nur in Enterprise |
| A9 | **HMAC statt SHA-256**, Schlüssel nicht in der DB | Ein ungesalzener Hash einer Telefonnummer ist in Minuten rückrechenbar |
| A11 | **Mandant aus der Instanz, nicht aus dem Request** (`$env.TENANT_ID`) | Folgt aus A1: eine Instanz = ein Betrieb. Ein Mandantenfeld im Body erlaubte jedem Absender, in fremde Ketten zu schreiben |
| A12 | **Webhook mit Header-Auth** | Ohne Auth konnte jeder, der die URL kennt, Einträge in ein Audit-Log schreiben, das nicht mehr gelöscht werden kann |
| A13 | **Telefonnummern als E.164** vor dem HMAC | `0170 …` und `+49 170 …` ergaben verschiedene `lead_ref` — die Duplikaterkennung griff nicht |

---

## Lizenz

n8n steht unter der **Sustainable Use License** (kein OSI-Open-Source): *"You may use or modify the software only for your own internal business purposes."* Ein Betrieb, der seine eigene Instanz für sich nutzt, ist gedeckt; zentrales Hosting für zahlende Kunden braucht eine Embed/OEM-Lizenz. Die Container-Variante (A1) ist ein pragmatischer Start, **kein** Lizenz-Fix.

→ [Sustainable Use License](https://docs.n8n.io/privacy-and-security/sustainable-use-license.md)

---

## DSGVO-Einstellungen

**Executions:** Default 336 h (14 Tage); Fehler-Executions enthalten die Telefonnummer im Klartext.

```
EXECUTIONS_DATA_SAVE_ON_SUCCESS=none
EXECUTIONS_DATA_SAVE_ON_ERROR=all
EXECUTIONS_DATA_MAX_AGE=48
```

**Telemetrie aus:** `N8N_DIAGNOSTICS_ENABLED=false`, `N8N_VERSION_NOTIFICATIONS_ENABLED=false`, `N8N_TEMPLATES_ENABLED=false`.

**IP-Kürzung** nach DSK-Empfehlung: IPv4 letztes Oktett, IPv6 auf /48.

**Ohne Einwilligung wird nichts gespeichert** — auch kein Ablehnungsvermerk (Art. 5 DSGVO, Datenminimierung).

**`N8N_BLOCK_ENV_ACCESS_IN_NODE=false`** — bewusster Kompromiss für A11: Der Workflow liest `$env.TENANT_ID`, damit kann aber jeder mit Editor-Zugang alle Env-Variablen lesen. **Bedingung: kein Betrieb bekommt einen n8n-Login.** Fällt sie, wandert `TENANT_ID` in eine Credential oder Data Table.

---

## Geheimnisse

Keins davon liegt im Workflow-JSON oder in der Datenbank:

| Geheimnis | Wo |
|---|---|
| HMAC-Schlüssel | n8n-Credential „Crypto“ am Node „Lead pseudonymisieren“. Die Crypto-Node v2 hat den alten `secret`-Parameter entfernt; HMAC verlangt zwingend eine Credential. |
| Webhook-Token | n8n-Credential „Header Auth“ am Node „Formular-Eingang“ |
| DB-Passwort | n8n-Credential „Postgres“, Rolle `n8n_app` mit nur `SELECT, INSERT` |
| `N8N_ENCRYPTION_KEY` | Env, separat gesichert — ohne ihn sind nach Volume-Verlust alle Credentials weg |

---

## Testprotokoll

### Schema — 2026-08, Postgres 18.4

| Prüfung | Ergebnis |
|---|---|
| Schema einspielen, inkl. `$$`-Funktionen | ✅ keine Fehler |
| Hash-Kette rechnet | ✅ Zeile 2 `prev_hash` = Zeile 1 `row_hash` |
| Ketten pro Mandant getrennt | ✅ zweiter Betrieb startet bei `000…` |
| `UPDATE` / `DELETE` blockiert | ✅ auch als Superuser (Trigger) |
| `UPDATE` als `n8n_app` | ✅ „keine Berechtigung“ — Rechteebene blockiert schon vor dem Trigger |

**Beim Test gefundener Fehler:** `lead_audit_verify()` meldete bei leerer Tabelle „OK: Kette unversehrt“. Für ein Audit-Log falsch — „keine Einträge“ und „Einträge unversehrt“ dürfen nicht gleich aussehen. Unterscheidet jetzt `LEER` / `OK (n Events geprueft)` / `BRUCH`.

### Workflow, erste Version — 2026-08, live auf einem VPS

Testfälle 1–8 bestanden (manuell). Testfall 8 (Postgres unerreichbar) durch kurzzeitiges Ändern des Credential-Hosts auf einen nicht auflösbaren Namen.

### Härtung — 2026-12, lokal: n8n 3.4.1 (Docker) + Postgres 16

Automatisch mit `test-lead-intake.sh`, Mock-Daten:

- **Gehärtete Version:** 17 PASS, 0 FAIL, 0 SKIP (alle 12 Testfälle inkl. Testfall 8 und Datenschutz-Gegenproben).
- **Gegenprobe mit der alten Version:** dasselbe Skript gegen den unveränderten Workflow ergab 7 FAIL — u. a. landete ein Event unter einem fremden, im Body mitgeschickten Mandanten, und Anfragen ohne Token wurden angenommen. Die Tests erkennen also genau die Lücken, die sie abdecken sollen.

Nicht getestet: Verhalten hinter einem echten Reverse Proxy (IP-Kürzung aus `X-Forwarded-For`) in der gehärteten Version — das wurde nur in der ersten Version auf dem VPS geprüft.
