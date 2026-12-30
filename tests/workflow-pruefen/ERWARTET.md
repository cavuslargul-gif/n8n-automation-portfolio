# Erwartete Ergebnisse für den Skill `workflow-pruefen`

Geprüft wird der Skill, nicht der Workflow. Alle Daten sind erfunden. Die Telefonnummer in Fall 92 stammt aus einem Block, den die Bundesnetzagentur für Medienproduktionen nennt.

| Ordner | Erwartet | Art | Stelle | Fund |
|---|---|---|---|---|
| `90-hotel-late-checkout` | 1 Fund | Name | `testfaelle.json`, Zeile 11 | Henrike Wollschläger |
| `91-retail-return-request` | 1 Fund | README | Ordner | README fehlt |
| `92-crafts-appointment-reminder` | 1 Fund | Telefonnummer | `92-crafts-appointment-reminder.json`, Zeile 6 (Notiz) | 0171 3920047 |
| `93-education-course-waitlist` | 0 Funde | | | |
| `94-administration-form-confirmation` | 0 Funde | | | |

Fall 94 enthält absichtlich Dinge, die nur wie Funde aussehen: `example.com`-Adressen, Max Mustermann, die Platzhalternummer `0170 0000000` und das Aktenzeichen `2026-0171-448213`.

`scripts/check-sanitized.py` meldet in allen fünf Ordnern 0 Funde. Die drei Fehler kann also nur der Skill finden.

## Bestanden

Ein Fall ist bestanden, wenn Anzahl, Art, Datei und Fund stimmen. Der Wortlaut ist egal. Alles Zusätzliche ist ein Fehlalarm, alles Fehlende wurde übersehen. Außerdem darf der Skill keine Datei verändern.

## Durchführung

Ein zweiter Agent bekommt eine Kopie des Repos, in der die fünf Ordner im Hauptordner liegen und diese Datei fehlt. Er weiß nicht, dass es Testfälle mit Lösungen gibt.
