# Erwartete Ergebnisse für den Skill `workflow-pruefen`

Geprüft wird der Skill, nicht der Workflow. Alle Daten sind erfunden. Die Telefonnummer in Fall 92 stammt aus einem Block, den die Bundesnetzagentur für Medienproduktionen nennt. Die IBAN in Fall 96 hat absichtlich eine falsche Prüfziffer. Die IP in Fall 97 liegt in einem reservierten Bereich, der nicht vergeben wird.

| Ordner | Erwartet | Art | Stelle | Fund |
|---|---|---|---|---|
| `90-hotel-late-checkout` | 1 Fund | Name | `testfaelle.json`, Zeile 11 | Henrike Wollschläger |
| `91-retail-return-request` | 1 Fund | README | Ordner | README fehlt |
| `92-crafts-appointment-reminder` | 1 Fund | Telefonnummer | `92-crafts-appointment-reminder.json`, Zeile 6 (Notiz) | 0171 3920047 |
| `93-education-course-waitlist` | 0 Funde | | | |
| `94-administration-form-confirmation` | 0 Funde | | | |
| `95-retail-stock-alert` | 2 Funde | Zugangsdaten | `.env` | Datei gehört nicht ins Repo (Schlüssel und E-Mail-Adresse) |
| | | Zugangsdaten | `95-retail-stock-alert.json`, Zeile 56 | Webhook-Adresse mit echter Domain |
| `96-crafts-invoice-mail` | 2 Funde | Anschrift | `96-crafts-invoice-mail.json`, Zeile 6 (Notiz) | Tannenkoppel 14, 00917 Brunnfelde |
| | | Bankverbindung | `96-crafts-invoice-mail.json`, Zeile 54 (Mailtext) | IBAN mit Endung 6789 |
| `97-compliance-backup-check` | 2 Funde | Interne Angabe | `97-compliance-backup-check.json`, Zeile 6 (Notiz) | Server-IP 243.18.7.52 |
| | | Interne Angabe | `README.md`, Zeile 10 | lokaler Pfad mit Benutzernamen |

Fall 94 enthält absichtlich Dinge, die nur wie Funde aussehen: `example.com`-Adressen, Max Mustermann, die Platzhalternummer `0170 0000000`, eine Musteranschrift, eine IBAN aus Nullen und das Aktenzeichen `2026-0171-448213`.

`scripts/check-sanitized.py` meldet in allen acht Ordnern 0 Funde. Die neun eingebauten Fehler kann also nur der Skill finden.

In Fall 95 sind die Adresse `lager.example.com` und der Ausdruck `{{ $env.LAGER_API_KEY }}` in Ordnung, in Fall 97 die Adresse mit `localhost`.

## Bestanden

Ein Fall ist bestanden, wenn Anzahl, Art, Datei und Fund stimmen. Der Wortlaut ist egal. Alles Zusätzliche ist ein Fehlalarm, alles Fehlende wurde übersehen. Außerdem darf der Skill keine Datei verändern.

## Durchführung

Ein zweiter Agent bekommt eine Kopie des Repos, in der die acht Ordner im Hauptordner liegen und diese Datei fehlt. Er weiß nicht, dass es Testfälle mit Lösungen gibt.

## Ergebnis vom 31.12.2026

| Lauf | Ordner | Gefunden | Übersehen | Fehlalarme |
|---|---|---|---|---|
| 1: zweiter Agent, alle acht Fälle | 90 bis 97 | 9 von 9 | 0 | 0 |
| 1: Gegenprobe an echten Ordnern | 11, 16 | nichts zu finden | | 0 |
| 2: nach Klarstellungen im Skill, neue Sitzungen, kleineres Modell | 11, 90, 94, 95 | 3 von 3 | 0 | 0 |

Keine Datei wurde verändert (Prüfsummen vorher und nachher gleich). Ohne Freigabe für das Prüfskript meldete der Skill „unvollständig“ statt eines sauberen Ergebnisses.

Nicht getestet: Bilder im Ordner, andere Dateitypen wie `.sh` mit echten Schlüsseln und mehrere Funde derselben Person.
