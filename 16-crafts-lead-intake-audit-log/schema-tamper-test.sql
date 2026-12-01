-- =====================================================================
-- Manipulationstest für lead_audit_event
--
-- Zweck: beweisen, dass die Hash-Kette hält und die Tabelle wirklich
-- append-only ist. Gleichzeitig die Demo der Hash-Kette.
--
-- Reihenfolge einhalten. Schritt 4 und 5 sollen FEHLSCHLAGEN.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Zwei Events schreiben, damit die Kette wirklich eine Kette ist
-- ---------------------------------------------------------------------
INSERT INTO lead_audit_event (tenant_id, lead_ref, event_type, consent_version, payload)
VALUES ('betrieb-a', repeat('a', 64), 'form_submitted', 'v1.0-2026-08',
        '{"form_source_url":"/kontakt-heizung","ip_anon":"203.0.113.0","opt_in_privacy":true}'::jsonb);

INSERT INTO lead_audit_event (tenant_id, lead_ref, event_type, payload)
VALUES ('betrieb-a', repeat('a', 64), 'call_initiated',
        '{"provider":"test","duration_s":0}'::jsonb);

-- Zweiter Mandant — beweist, dass die Ketten getrennt laufen
INSERT INTO lead_audit_event (tenant_id, lead_ref, event_type, consent_version, payload)
VALUES ('betrieb-b', repeat('b', 64), 'form_submitted', 'v1.0-2026-08',
        '{"form_source_url":"/kontakt-elektro","ip_anon":"198.51.100.0"}'::jsonb);


-- ---------------------------------------------------------------------
-- 2. Kette prüfen  →  erwartet: "OK: Kette unversehrt"
-- ---------------------------------------------------------------------
SELECT * FROM lead_audit_verify('betrieb-a');
SELECT * FROM lead_audit_verify('betrieb-b');


-- ---------------------------------------------------------------------
-- 3. Kette sichtbar machen — so sieht die Kette aus
-- ---------------------------------------------------------------------
SELECT event_id,
       tenant_id,
       event_type,
       left(prev_hash, 12) AS prev_hash,
       left(row_hash, 12)  AS row_hash
  FROM lead_audit_event
 ORDER BY tenant_id, event_id;
-- Jede Zeile trägt den Hash der vorherigen. Bei Betrieb A beginnt
-- die Kette mit 000000000000, bei Betrieb B ebenfalls — getrennte Ketten.


-- ---------------------------------------------------------------------
-- 4. Manipulationsversuch  →  MUSS fehlschlagen
--    erwartet: lead_audit_event ist append-only (UPDATE nicht erlaubt)
-- ---------------------------------------------------------------------
UPDATE lead_audit_event
   SET event_type = 'manipuliert'
 WHERE event_id = 1;


-- ---------------------------------------------------------------------
-- 5. Löschversuch  →  MUSS fehlschlagen
--    erwartet: lead_audit_event ist append-only (DELETE nicht erlaubt)
-- ---------------------------------------------------------------------
DELETE FROM lead_audit_event
 WHERE event_id = 1;


-- ---------------------------------------------------------------------
-- 6. Optional: Kettenbruch simulieren
--
-- Beweist, dass lead_audit_verify() eine Manipulation auch dann findet,
-- wenn jemand die Trigger umgeht (z. B. als Superuser mit DISABLE TRIGGER).
-- NUR auf der Testdatenbank ausführen.
-- ---------------------------------------------------------------------
-- ALTER TABLE lead_audit_event DISABLE TRIGGER trg_lead_audit_immutable;
-- UPDATE lead_audit_event SET event_type = 'manipuliert' WHERE event_id = 1;
-- ALTER TABLE lead_audit_event ENABLE TRIGGER trg_lead_audit_immutable;
--
-- SELECT * FROM lead_audit_verify('betrieb-a');
--   → erwartet: "BRUCH: Zeileninhalt nachtraeglich veraendert" bei event_id 1
--
-- Genau dieser Nachweis ist der Unterschied zwischen "wir haben ein Log"
-- und "wir merken, wenn jemand das Log anfasst".


-- ---------------------------------------------------------------------
-- Aufräumen (nur Testdatenbank — auf Produktivsystemen niemals!)
-- ---------------------------------------------------------------------
-- ALTER TABLE lead_audit_event DISABLE TRIGGER trg_lead_audit_immutable;
-- TRUNCATE lead_audit_event RESTART IDENTITY;
-- ALTER TABLE lead_audit_event ENABLE TRIGGER trg_lead_audit_immutable;
