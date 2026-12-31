---
name: workflow-pruefen
description: Prüft genau einen Workflow-Ordner dieses Repos vor der Veröffentlichung auf Zugangsdaten, private Adressen und Webhooks, Personennamen, Telefonnummern, Anschriften, Bankverbindungen, interne Angaben wie Server-IPs und eine fehlende README. Gibt nur eine Fundliste aus und ändert nichts.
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
2. Liste alle Dateien des Ordners auf, auch in Unterordnern und auch versteckte wie `.env`. Lies jede Textdatei ganz, nicht nur JSON und Markdown: Das Skript öffnet zum Beispiel `.sh`, `.sql` und `.env.example` nicht.
   Sieh dir Bilddateien im Ordner ebenfalls an. Screenshots zeigen oft Tokens, Adressen oder Namen, und dort sucht kein Skript.
   Bilder, die nur verlinkt sind, lädst du nicht herunter. Nenne sie mit Datei und Zeile unter „Nicht geprüft“, damit der Mensch sie ansieht.
3. Prüfe die sieben Regeln unten. Sie decken ab, was das Skript nicht sieht.
4. Berichte im Format unten.

## Regeln

**Zugangsdaten:** Das Skript findet in `.json` und `.md` bekannte Schlüsselformen, E-Mail-Adressen, n8n-IDs und die eigene n8n-Adresse. Ergänze, was es übersieht:
- eine `.env`-Datei. Sie gehört nie ins Repo und ist als Ganzes ein Fund. Nenne, was darin steht, aber zähle den Inhalt nicht einzeln. Vorlagen wie `.env.example` sind erlaubt, solange nur Platzhalter oder leere Werte darin stehen.
- Schlüssel, Tokens, Passwörter und E-Mail-Adressen in allen anderen Dateien, zum Beispiel `.sh` und `.sql`
- Schlüssel ohne bekannte Form, etwa in einer URL (`?key=...`) oder in einem Feld, das nach Schlüssel klingt
- Webhook-Adressen mit echter Domain und Adressen von Diensten wie Slack oder Discord, die den Zugang schon enthalten. Wer sie kennt, kann sie aufrufen.
- im Webhook-Node ein `path`, der eine zufällige ID ist

Kein Fund sind Platzhalter (`your-...`, leere Werte, `example.com`), `localhost`, Ausdrücke wie `={{ $env.X }}` und ein sprechender `path` wie `lead-intake`.

**README:** Direkt im Ordner liegt eine `README.md`, und sie ist nicht leer. Sonst ist das ein Fund.

**Namen:** Ein Fund ist jeder Name einer Person, also Vor- und Nachname oder Anrede mit Nachname, egal ob in Testdaten, Notizen, Mailtexten, Node-Namen oder der README. Du kannst nicht wissen, ob es die Person gibt. Melde den Namen deshalb auch dann, wenn er erfunden wirkt.
Kein Fund sind:
- übliche Platzhalter wie Max Mustermann, Erika Mustermann oder Jane Doe
- Rollen und Bezeichnungen wie „Testkunde 1“ oder „Sachbearbeitung“
- Firmen, Produkte, Orte, Feldnamen wie „Nachname“ und Ausdrücke wie `{{ $json.name }}`
- Gül Cavuslar als Autorin
- Namen in Testdaten, wenn dieselbe Datei oder die README ausdrücklich sagt, dass sie erfunden sind. Ein allgemeiner Satz wie „All mock data“ genügt. Nenne die Stelle dieser Aussage unter „Ausgenommen“.

**Telefonnummern:** Ein Fund ist jede Telefonnummer, auch in Notizen und Kommentaren. Kein Fund ist nur die Platzhalterform dieses Repos: Nach der Vorwahl stehen lauter Nullen, höchstens die letzte Ziffer ist anders, zum Beispiel `0170 0000000`. Andere Zahlen wie Bestellnummern, Beträge, Datumsangaben, Positionen und IDs sind keine Telefonnummern.

**Anschriften:** Ein Fund ist jede Straße mit Hausnummer, mit oder ohne Postleitzahl und Ort. Ein Ort allein ist kein Fund. Kein Fund sind Platzhalter wie „Musterstraße 1, 12345 Musterstadt“ und Testdaten, die wie bei den Namen als erfunden gekennzeichnet sind. Auch hier genügt der allgemeine Satz.

**Bankverbindungen:** Ein Fund ist jede IBAN, jede Kontonummer mit Bankleitzahl und jede Kartennummer, auch wenn die Prüfziffer nicht stimmt. IBAN, BIC und Bankname an derselben Stelle zählen zusammen als ein Fund. Kein Fund ist nur eine Nummer aus lauter Nullen nach dem Länderkürzel, zum Beispiel `DE00 0000 0000 0000 0000 00`.

**Interne Angaben:** Ein Fund ist jede Angabe, die verrät, wo etwas läuft oder wem ein Rechner gehört: IP-Adressen, Server- oder VPS-IDs und lokale Pfade mit Benutzernamen wie `C:\Users\...` oder `/home/...`. Kein Fund sind `localhost`, `127.0.0.1`, `0.0.0.0`, die Beispielbereiche `192.0.2.x`, `198.51.100.x` und `203.0.113.x` sowie relative Pfade und Pfade mit Platzhaltern wie `C:\Users\<name>`.

## Zählen

Dieselbe Person, Nummer, Anschrift, Bankverbindung oder derselbe Schlüssel ist ein Fund, auch bei mehreren Stellen. Nenne dann alle Stellen. Meldet das Skript etwas, das du auch selbst gesehen hast, zählt es einmal.

Nenne Schlüssel, Tokens und Passwörter nie im Wortlaut, höchstens die ersten vier Zeichen. Bei Webhook-Adressen reicht die Domain, bei Bankverbindungen reichen die letzten vier Ziffern. Namen, Telefonnummern und Anschriften schreibst du aus, damit man sie findet.

## Bericht

Halte dich genau an diese Form. Lass die Tabelle bei 0 Funden weg.

```
Ordner: <ordner>
Ergebnis: <Anzahl> Funde (bei einem: 1 Fund)

| Nr. | Art | Datei und Zeile | Fund |
|---|---|---|---|

Skript: <Befehl>, Exit-Code, <Anzahl> Funde in diesem Ordner, <Anzahl> in anderen
Gelesen: <alle Dateien>
Ausgenommen: <nur Grenzfälle mit Begründung, nicht jeder Platzhalter, oder keine>
Nicht geprüft: Git-Verlauf<, dazu verlinkte Bilder mit Datei und Zeile>
```

Art ist eine von: Zugangsdaten (auch alles aus dem Skript), Name, Telefonnummer, Anschrift, Bankverbindung, Interne Angabe, README.

Ließ sich das Skript nicht starten oder eine Datei nicht lesen, schreib als Ergebnis „unvollständig, bisher <Anzahl> Funde“ und den Grund unter „Nicht geprüft“. Sperrt eine Berechtigungsregel eine Datei, umgehe sie nicht über die Shell, sondern nenne die Datei dort. Eine Prüfung, die nicht lief, darf nie wie ein sauberes Ergebnis aussehen.
