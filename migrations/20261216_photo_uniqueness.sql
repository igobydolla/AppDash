CREATE FUNCTION discovery.photo_identity(u text) RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $fn$
SELECT md5(CASE WHEN u LIKE 'data:%' THEN u ELSE regexp_replace(regexp_replace(regexp_replace(u,'#.*$',''),'([?&])(w|h|width|height|q|quality|fit|crop|dpr|resize|format|auto)=[^&]*','\1','gi'),'[?&]+$','') END)
$fn$;
CREATE FUNCTION discovery.reject_repeated_photos() RETURNS trigger LANGUAGE plpgsql AS $fn$
DECLARE repeated boolean;
BEGIN
 IF TG_OP='UPDATE' AND NEW.images IS NOT DISTINCT FROM OLD.images THEN RETURN NEW; END IF;
 PERFORM pg_advisory_xact_lock(875420611);
 SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(COALESCE(NEW.images,'[]'::jsonb)) x WHERE COALESCE(x->>'url','')='' GROUP BY x->>'url') OR EXISTS(SELECT 1 FROM jsonb_array_elements(COALESCE(NEW.images,'[]'::jsonb)) x GROUP BY discovery.photo_identity(x->>'url') HAVING count(*)>1) INTO repeated;
 IF repeated THEN RAISE EXCEPTION 'Duplicate or missing photo URL in prospect' USING ERRCODE='23514'; END IF;
 IF EXISTS(SELECT 1 FROM discovery.prospects p CROSS JOIN LATERAL jsonb_array_elements(p.images) y CROSS JOIN LATERAL jsonb_array_elements(COALESCE(NEW.images,'[]'::jsonb)) x WHERE p.id<>NEW.id AND discovery.photo_identity(y->>'url')=discovery.photo_identity(x->>'url')) THEN RAISE EXCEPTION 'Photo has already been used by another prospect' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END
$fn$;
CREATE TRIGGER enforce_photo_uniqueness BEFORE INSERT OR UPDATE OF images ON discovery.prospects FOR EACH ROW EXECUTE FUNCTION discovery.reject_repeated_photos();
