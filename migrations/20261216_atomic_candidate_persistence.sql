CREATE UNIQUE INDEX acquisition_candidate_domain_unique ON discovery.acquisition_jobs ((lower(checkpoint->>'domain'))) WHERE checkpoint->>'kind'='candidate';
CREATE FUNCTION discovery.persist_candidate(task_id uuid, payload jsonb, global_target integer DEFAULT 100) RETURNS bigint LANGUAGE plpgsql AS $fn$
DECLARE task discovery.acquisition_jobs%ROWTYPE; inserted_id bigint;
BEGIN
 PERFORM pg_advisory_xact_lock(875420611);
 SELECT * INTO task FROM discovery.acquisition_jobs WHERE id=task_id FOR UPDATE;
 IF NOT FOUND OR task.checkpoint->>'kind'<>'candidate' OR task.status<>'running' THEN RAISE EXCEPTION 'Candidate not claimed'; END IF;
 IF (SELECT count(*) FROM discovery.prospects)>=global_target THEN RETURN NULL; END IF;
 IF lower(payload->>'domain') IS DISTINCT FROM lower(task.checkpoint->>'domain') OR COALESCE(payload->>'location','')='' OR COALESCE(payload->'outreach'->'contact'->>'person','')='' OR COALESCE(payload->'outreach'->'contact'->>'role','')='' OR COALESCE(payload->'outreach'->'contact'->>'source','')='' OR COALESCE(payload->'outreach'->>'recipient',payload->'outreach'->'contact'->>'phone',payload->'outreach'->'contact'->>'linkedin','')='' THEN RAISE EXCEPTION 'Candidate evidence gate rejected'; END IF;
 IF jsonb_array_length(COALESCE(payload->'images','[]'::jsonb))<3 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(payload->'images') a WHERE a->>'type'='exterior') OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(payload->'images') a WHERE a->>'type' IN ('arrival','lobby')) OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(payload->'images') a WHERE a->>'type' IN ('workspace','window')) OR EXISTS(SELECT 1 FROM jsonb_array_elements(payload->'images') a WHERE COALESCE(a->>'source','')='' OR COALESCE(a->>'title','')='') THEN RAISE EXCEPTION 'Photo evidence gate rejected'; END IF;
 INSERT INTO discovery.prospects(id,name,website,domain,location,evidence,images,qualification,outreach,status) OVERRIDING SYSTEM VALUE VALUES ((SELECT COALESCE(max(id),0)+1 FROM discovery.prospects),payload->>'name',payload->>'website',lower(payload->>'domain'),payload->>'location',COALESCE(payload->'evidence','[]'::jsonb),payload->'images',COALESCE(payload->'qualification','{}'::jsonb),payload->'outreach','discovered') ON CONFLICT(domain) DO NOTHING RETURNING id INTO inserted_id;
 IF inserted_id IS NULL THEN RAISE EXCEPTION 'Domain already saved'; END IF;
 UPDATE discovery.acquisition_jobs SET status='succeeded',stage='persisted',prospect_id=inserted_id,updated_at=now(),logs=logs||jsonb_build_array(jsonb_build_object('at',now(),'message','Verified record persisted atomically')) WHERE id=task_id;
 RETURN inserted_id;
END
$fn$;
