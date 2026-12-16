import {neon} from '@neondatabase/serverless';
import {randomUUID} from 'node:crypto';
const seeds=[['Work & Co','work.co'],['Big Human','bighuman.com'],['Fueled','fueled.com'],['R/GA','rga.com'],['Method','method.com']];
const plain=s=>s.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi,' ').replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi,' ').replace(/<[^>]+>/g,' ').replace(/\s+/g,' ');
async function run(sql,id){
const log=async(stage,message)=>sql`UPDATE discovery.acquisition_jobs SET stage=${stage},updated_at=now(),logs=logs||jsonb_build_array(jsonb_build_object('at',now(),'message',${message})) WHERE id=${id}::uuid`;
try{
const existing=await sql`SELECT domain FROM discovery.prospects`;
for(const [name,domain] of seeds){
if(existing.some(x=>x.domain===domain))continue;
const website='https://'+domain+'/';
await log('research','Checking official website: '+domain);
try{
const response=await fetch(website,{signal:AbortSignal.timeout(7000),headers:{'User-Agent':'AppDash research pilot/1.0'}});
if(!response.ok)continue;
const html=await response.text(), page=plain(html);
const city=page.match(/New York(?: City)?|\bNYC\b/i), service=page.match(/digital product|product design|product development|digital experience|software development/i);
if(!city||!service)continue;
const email=(html.match(/mailto:([a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,})/i)||[])[1]||null;
const evidence=[{url:website,location:city[0],service:service[0],checked:new Date().toISOString()}];
const qualification={approval:'unconfirmed',pilot:true,limitations:['Decision-maker and demand not verified','Images not verified']};
const outreach={recipient:email,source:website,delivery_status:'not_sent',verification:email?'official_public_contact':'unverified'};
await log('persist','Verified NYC and service match; saving candidate for review');
const rows=await sql`WITH inserted AS (INSERT INTO discovery.prospects(id,name,website,domain,location,evidence,qualification,outreach) SELECT COALESCE(MAX(id),0)+1,${name},${website},${domain},'New York',${JSON.stringify(evidence)}::jsonb,${JSON.stringify(qualification)}::jsonb,${JSON.stringify(outreach)}::jsonb FROM discovery.prospects HAVING NOT EXISTS (SELECT 1 FROM discovery.prospects WHERE domain=${domain}) ON CONFLICT DO NOTHING RETURNING id) UPDATE discovery.acquisition_jobs SET status='succeeded',stage='review_required',prospect_id=inserted.id,updated_at=now(),logs=logs||jsonb_build_array(jsonb_build_object('at',now(),'message','Candidate saved; enrichment remains unverified')) FROM inserted WHERE acquisition_jobs.id=${id}::uuid RETURNING acquisition_jobs.*`;
if(rows.length)return rows[0];
}catch(e){await log('research','Candidate check failed: '+domain);}
}
throw Error('No new candidate passed official-site checks');
}catch(e){const rows=await sql`UPDATE discovery.acquisition_jobs SET status='failed',updated_at=now(),logs=logs||jsonb_build_array(jsonb_build_object('at',now(),'message',${String(e.message).slice(0,200)})) WHERE id=${id}::uuid RETURNING *`;return rows[0];}
}
export default async function(req,res){
try{
const sql=neon(process.env.DATABASE_URL);
if(req.method==='GET')return res.json({jobs:await sql`SELECT * FROM discovery.acquisition_jobs ORDER BY created_at DESC LIMIT 10`});
if(req.method!=='POST')return res.status(405).end();
const body=req.body||{};let jobs;
if(body.action==='retry'){jobs=await sql`UPDATE discovery.acquisition_jobs SET status='running',updated_at=now() WHERE id=${body.id}::uuid AND status='failed' RETURNING *`;}
else{const id=randomUUID();jobs=await sql`INSERT INTO discovery.acquisition_jobs(id,status,logs) SELECT ${id}::uuid,'running',jsonb_build_array(jsonb_build_object('at',now(),'message','Zero-spend official-site pilot started')) WHERE NOT EXISTS (SELECT 1 FROM discovery.acquisition_jobs WHERE status IN ('queued','running','failed')) RETURNING *`;}
if(!jobs.length)return res.status(409).json({error:'An acquisition already exists'});
return res.json({job:await run(sql,jobs[0].id)});
}catch(e){return res.status(500).json({error:'Acquisition unavailable'});}
}