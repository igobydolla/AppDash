import {neon} from '@neondatabase/serverless';
import {randomUUID} from 'node:crypto';
export default async function(req,res){
try{
const sql=neon(process.env.DATABASE_URL);
if(req.method==='GET'){const jobs=await sql`SELECT * FROM discovery.acquisition_jobs ORDER BY created_at DESC LIMIT 10`;return res.json({jobs});}
if(req.method!=='POST')return res.status(405).end();
const body=req.body||{};
if(body.action==='retry'){
const jobs=await sql`UPDATE discovery.acquisition_jobs SET status='queued',updated_at=now(),logs=logs||jsonb_build_array(jsonb_build_object('at',now(),'message','Retry requested')) WHERE id=${body.id}::uuid AND status='failed' RETURNING *`;
return res.json({job:jobs[0]||null});}
const id=randomUUID();
const jobs=await sql`INSERT INTO discovery.acquisition_jobs(id,logs) SELECT ${id}::uuid,jsonb_build_array(jsonb_build_object('at',now(),'message','Zero-spend pilot queued')) WHERE NOT EXISTS (SELECT 1 FROM discovery.acquisition_jobs WHERE status IN ('queued','running','failed')) RETURNING *`;
return res.status(jobs.length?201:409).json({job:jobs[0]||null,error:jobs.length?undefined:'An acquisition already exists'});
}catch(e){return res.status(500).json({error:'Acquisition storage unavailable'});}
}