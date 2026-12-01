-- =====================================================================
-- Modul 1 "Lead-Retter" — Audit-Log
-- Append-only Event-Log mit Hash-Kette pro Mandant (PostgreSQL 13+)
--
-- Designprinzip: n8n schreibt nur Events, niemals Updates. Jede Zeile
-- wird beim INSERT per Trigger in die Hash-Kette ihres Mandanten
-- eingehaengt. Wird nachtraeglich eine Zeile veraendert oder entfernt,
-- bricht die Kette und lead_audit_verify() zeigt genau an, wo.
--
-- Mandantenfaehig von Anfang an: jeder Handwerksbetrieb ist ein tenant.
-- Die Ketten sind voneinander unabhaengig, damit ein Kunde bei
-- Kuendigung sein vollstaendiges, in sich pruefbares Archiv bekommt.
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------
-- 1. Event-Tabelle
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lead_audit_event (
    event_id        BIGSERIAL    PRIMARY KEY,
    event_ts        TIMESTAMPTZ  NOT NULL DEFAULT clock_timestamp(),

    -- Handwerksbetrieb, dem dieses Event gehoert
    tenant_id       TEXT         NOT NULL,

    -- HMAC-SHA256 der Telefonnummer bzw. E-Mail (Schluessel liegt NICHT in der DB)
    lead_ref        CHAR(64)     NOT NULL,

    -- form_submitted | call_initiated | call_completed | whatsapp_sent |
    -- booking_created | erp_synced | export_delivered
    event_type      TEXT         NOT NULL,

    -- Version des Einwilligungstextes, dem der Kunde zugestimmt hat
    consent_version TEXT,

    -- Event-spezifische Metadaten, bewusst ohne Klartext-Kontaktdaten
    payload         JSONB        NOT NULL DEFAULT '{}'::jsonb,

    -- Hash-Kette (wird vom Trigger gesetzt, nie von der Anwendung)
    prev_hash       CHAR(64),
    row_hash        CHAR(64)
);

CREATE INDEX IF NOT EXISTS idx_lead_audit_tenant   ON lead_audit_event (tenant_id, event_id);
CREATE INDEX IF NOT EXISTS idx_lead_audit_lead_ref ON lead_audit_event (tenant_id, lead_ref);
CREATE INDEX IF NOT EXISTS idx_lead_audit_ts       ON lead_audit_event (tenant_id, event_ts);
CREATE INDEX IF NOT EXISTS idx_lead_audit_type     ON lead_audit_event (tenant_id, event_type);

-- ---------------------------------------------------------------------
-- 2. Hash-Kette beim INSERT (pro Mandant)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION lead_audit_chain() RETURNS TRIGGER AS $$
DECLARE
    v_prev CHAR(64);
BEGIN
    -- Serialisiert konkurrierende Inserts desselben Mandanten,
    -- damit die Kette lueckenlos bleibt. Andere Mandanten blockieren nicht.
    PERFORM pg_advisory_xact_lock(hashtext('lead_audit_event'), hashtext(NEW.tenant_id));

    SELECT row_hash INTO v_prev
      FROM lead_audit_event
     WHERE tenant_id = NEW.tenant_id
     ORDER BY event_id DESC
     LIMIT 1;

    NEW.prev_hash := COALESCE(v_prev, repeat('0', 64));
    NEW.row_hash  := encode(digest(
          NEW.prev_hash
       || NEW.event_ts::text
       || NEW.tenant_id
       || NEW.lead_ref
       || NEW.event_type
       || COALESCE(NEW.consent_version, '')
       || NEW.payload::text
    , 'sha256'), 'hex');

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_lead_audit_chain ON lead_audit_event;
CREATE TRIGGER trg_lead_audit_chain
    BEFORE INSERT ON lead_audit_event
    FOR EACH ROW EXECUTE FUNCTION lead_audit_chain();

-- ---------------------------------------------------------------------
-- 3. UPDATE / DELETE hart blockieren
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION lead_audit_immutable() RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'lead_audit_event ist append-only (% nicht erlaubt)', TG_OP;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_lead_audit_immutable ON lead_audit_event;
CREATE TRIGGER trg_lead_audit_immutable
    BEFORE UPDATE OR DELETE ON lead_audit_event
    FOR EACH ROW EXECUTE FUNCTION lead_audit_immutable();

-- ---------------------------------------------------------------------
-- 4. Integritaetspruefung — Grundlage fuer den Monatsreport
--    SELECT * FROM lead_audit_verify('betrieb-a');
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION lead_audit_verify(p_tenant TEXT)
RETURNS TABLE (event_id BIGINT, status TEXT) AS $$
DECLARE
    r         RECORD;
    v_expect  CHAR(64);
    v_prev    CHAR(64) := repeat('0', 64);
    v_broken  BOOLEAN  := FALSE;
    v_count   INT      := 0;
BEGIN
    FOR r IN SELECT * FROM lead_audit_event
              WHERE tenant_id = p_tenant
              ORDER BY event_id LOOP

        v_count := v_count + 1;

        v_expect := encode(digest(
              v_prev
           || r.event_ts::text
           || r.tenant_id
           || r.lead_ref
           || r.event_type
           || COALESCE(r.consent_version, '')
           || r.payload::text
        , 'sha256'), 'hex');

        IF r.prev_hash IS DISTINCT FROM v_prev THEN
            event_id := r.event_id;
            status   := 'BRUCH: prev_hash passt nicht (Zeile geloescht oder eingefuegt?)';
            v_broken := TRUE;
            RETURN NEXT;
        ELSIF r.row_hash IS DISTINCT FROM v_expect THEN
            event_id := r.event_id;
            status   := 'BRUCH: Zeileninhalt nachtraeglich veraendert';
            v_broken := TRUE;
            RETURN NEXT;
        END IF;

        v_prev := r.row_hash;
    END LOOP;

    -- Leer und unversehrt duerfen nicht gleich aussehen: eine leere
    -- Tabelle ist kein Nachweis, sondern das Fehlen eines Nachweises.
    IF v_count = 0 THEN
        event_id := NULL;
        status   := 'LEER: keine Events fuer diesen Mandanten';
        RETURN NEXT;
    ELSIF NOT v_broken THEN
        event_id := NULL;
        status   := format('OK: Kette unversehrt (%s Events geprueft)', v_count);
        RETURN NEXT;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- ---------------------------------------------------------------------
-- 5. Rechte: n8n darf lesen und schreiben, nicht aendern
-- ---------------------------------------------------------------------
-- Einmalig anlegen und Passwort ersetzen:
--   CREATE ROLE n8n_app LOGIN PASSWORD 'HIER_ERSETZEN';
--
-- GRANT SELECT, INSERT            ON lead_audit_event TO n8n_app;
-- GRANT USAGE                     ON SEQUENCE lead_audit_event_event_id_seq TO n8n_app;
-- GRANT EXECUTE                   ON FUNCTION lead_audit_verify(TEXT) TO n8n_app;
-- REVOKE UPDATE, DELETE, TRUNCATE ON lead_audit_event FROM n8n_app;

-- ---------------------------------------------------------------------
-- Schnelltest
-- ---------------------------------------------------------------------
-- INSERT INTO lead_audit_event (tenant_id, lead_ref, event_type, consent_version, payload)
-- VALUES ('betrieb-a', repeat('a',64), 'form_submitted', 'v1.0-2026-08',
--         '{"form_source_url":"/kontakt-heizung","ip_anon":"203.0.113.0"}'::jsonb);
--
-- SELECT * FROM lead_audit_verify('betrieb-a');   -- -> OK: Kette unversehrt
-- UPDATE lead_audit_event SET event_type = 'x' WHERE event_id = 1;  -- -> Exception
