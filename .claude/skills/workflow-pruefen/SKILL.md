---
name: workflow-pruefen
description: Prüft genau einen Workflow-Ordner dieses Repos vor der Veröffentlichung auf echte Zugangsdaten, Personennamen, Telefonnummern und eine fehlende README. Gibt nur eine Fundliste aus und ändert nichts.
argument-hint: "[ordner]"
disable-model-invocation: true
allowed-tools: Read Glob Grep Bash(uv run python scripts/check-sanitized.py) Bash(python3 scripts/check-sanitized.py)
disallowed-tools: Edit Write NotebookEdit
---
Prüfe den Workflow-Ordner `$ARGUMENTS`. Das Repo ist öffentlich: Was hier übersehen wird, kann jeder lesen.

Ändere nichts, auch nicht über die Shell. Du meldest Funde, der Mensch entscheidet. Schlage keine fertigen Korrekturen vor.

Fehlt der Ordnername oder gibt es den Ordner nicht, sag das und hör auf. Rate keinen anderen Ordner.

## Ablauf

1. Starte im Hauptordner des Repos `uv run python scripts/check-sanitized.py`. Ohne `uv` nimm `python3 scripts/check-sanitized.py`.
   Das Skript prüft immer das ganze Repo. Übernimm nur Zeilen, die mit dem geprüften Ordner beginnen. Zähle die übrigen nur.
2. Liste alle Dateien des Ordners auf, auch in Unterordnern. Lies jede Textdatei ganz, nicht nur JSON und Markdown: Das Skript öffnet zum Beispiel `.sh`, `.sql` und `.env.example` nicht.
3. Prüfe die drei Regeln unten. Das Skript kennt sie nicht.
4. Berichte im Format unten.

## Regeln

**README:** Direkt im Ordner liegt eine `README.md`, und sie ist nicht leer. Sonst ist das ein Fund.

**Namen:** Ein Fund ist jeder Name einer Person, also Vor- und Nachname oder Anrede mit Nachname, egal ob in Testdaten, Notizen, Mailtexten, Node-Namen oder der README. Du kannst nicht wissen, ob es die Person gibt. Melde den Namen deshalb auch dann, wenn er erfunden wirkt.
Kein Fund sind:
- übliche Platzhalter wie Max Mustermann, Erika Mustermann oder Jane Doe
- Rollen und Bezeichnungen wie „Testkunde 1“ oder „Sachbearbeitung“
- Firmen, Produkte, Orte, Feldnamen wie „Nachname“ und Ausdrücke wie `{{ $json.name }}`
- Gül Cavuslar als Autorin
- Namen in Testdaten, wenn dieselbe Datei oder die README ausdrücklich sagt, dass diese Namen erfunden sind. Nenne die Stelle dieser Aussage unter „Ausgenommen“.

**Telefonnummern:** Ein Fund ist jede Telefonnummer, auch in Notizen und Kommentaren. Kein Fund ist nur die Platzhalterform dieses Repos: Nach der Vorwahl stehen lauter Nullen, höchstens die letzte Ziffer ist anders, zum Beispiel `0170 0000000`. Andere Zahlen wie Bestellnummern, Beträge, Datumsangaben, Positionen und IDs sind keine Telefonnummern.

## Zählen

Dieselbe Person, dieselbe Nummer oder derselbe Schlüssel ist ein Fund, auch bei mehreren Stellen. Nenne dann alle Stellen. Meldet das Skript etwas, das du auch selbst gesehen hast, zählt es einmal.

Nenne Schlüssel und Tokens nie im Wortlaut, höchstens die ersten vier Zeichen. Namen und Telefonnummern schreibst du aus, damit man sie findet.

## Bericht

Halte dich genau an diese Form. Lass die Tabelle bei 0 Funden weg.

```
Ordner: <ordner>
Ergebnis: <Anzahl> Funde

| Nr. | Art | Datei und Zeile | Fund |
|---|---|---|---|

Skript: <Befehl>, Exit-Code, <Anzahl> Funde in diesem Ordner, <Anzahl> in anderen
Gelesen: <alle Dateien>
Ausgenommen: <Fall und Begründung, oder keine>
Nicht geprüft: <zum Beispiel Bilder und verlinkte Screenshots, oder nichts>
```

Art ist eine von: Zugangsdaten/Kennung (alles aus dem Skript), Name, Telefonnummer, README.

Ließ sich das Skript nicht starten oder eine Datei nicht lesen, schreib als Ergebnis „unvollständig, bisher <Anzahl> Funde“ und den Grund unter „Nicht geprüft“. Eine Prüfung, die nicht lief, darf nie wie ein sauberes Ergebnis aussehen.
