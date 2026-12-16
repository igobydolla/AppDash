CREATE FUNCTION discovery.building_identity(address text) RETURNS text LANGUAGE plpgsql IMMUTABLE STRICT AS $fn$
DECLARE s text;
BEGIN
 s:=lower(trim(address));
 IF s ~ '(one|1) world trade center|285 fulton' THEN RETURN '1 world trade center'; END IF;
 IF s ~ '(three|3) world trade center|175 greenwich' THEN RETURN '3 world trade center'; END IF;
 IF s ~ '(four|4) world trade center|150 greenwich' THEN RETURN '4 world trade center'; END IF;
 s:=regexp_replace(s,'[·,].*$','','g');
 s:=regexp_replace(s,'\m(avenue|ave\.?)\M','ave','g');
 s:=regexp_replace(s,'\m(street|st\.?)\M','st','g');
 s:=regexp_replace(s,'\m(west|w\.?)\M','w','g');
 s:=regexp_replace(s,'\m(east|e\.?)\M','e','g');
 s:=regexp_replace(s,'\m(road|rd\.?)\M','rd','g');
 s:=regexp_replace(s,'\m(first|1st)\M','1','g');
 s:=regexp_replace(s,'\m(second|2nd)\M','2','g');
 s:=regexp_replace(s,'\m(third|3rd)\M','3','g');
 s:=regexp_replace(s,'\m(fourth|4th)\M','4','g');
 s:=regexp_replace(s,'\m(fifth|5th)\M','5','g');
 s:=regexp_replace(s,'\m(sixth|6th)\M','6','g');
 s:=regexp_replace(s,'\m(seventh|7th)\M','7','g');
 s:=regexp_replace(s,'\m(eighth|8th)\M','8','g');
 s:=regexp_replace(s,'\m(ninth|9th)\M','9','g');
 s:=regexp_replace(s,'\m(tenth|10th)\M','10','g');
 s:=regexp_replace(s,'([0-9]+)(st|nd|rd|th)\M','\1','g');
 s:=regexp_replace(s,'\m(floor|suite|unit|fl|apt)\M.*$|#.*$','','g');
 s:=regexp_replace(s,'[^a-z0-9 ]','','g');
 s:=trim(regexp_replace(s,'\s+',' ','g'));
 IF s !~ '^[0-9]+ ' THEN RETURN NULL; END IF;
 IF s='32 ave of the americas' OR s='32 6 ave' THEN RETURN '32 ave of the americas'; END IF;
 RETURN s;
END
$fn$;
CREATE FUNCTION discovery.reject_repeated_buildings() RETURNS trigger LANGUAGE plpgsql AS $fn$
DECLARE k text;
BEGIN
 IF TG_OP='UPDATE' AND NEW.location IS NOT DISTINCT FROM OLD.location THEN RETURN NEW; END IF;
 PERFORM pg_advisory_xact_lock(875420611);
 k:=discovery.building_identity(NEW.location);
 IF k IS NULL THEN RAISE EXCEPTION 'Verified numeric building address required'; END IF;
 IF EXISTS(SELECT 1 FROM discovery.prospects p WHERE p.id<>NEW.id AND discovery.building_identity(p.location)=k) THEN RAISE EXCEPTION 'Building already represented in inventory' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END
$fn$;
CREATE TRIGGER enforce_building_uniqueness BEFORE INSERT OR UPDATE OF location ON discovery.prospects FOR EACH ROW EXECUTE FUNCTION discovery.reject_repeated_buildings();