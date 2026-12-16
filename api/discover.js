import {neon} from '@neondatabase/serverless';
export default async function(req,res){
 try{
  const sql=neon(process.env.DATABASE_URL);
  if(req.method!=='GET'){return res.status(405).json({error:'Batch execution is handled by the persistent researcher; this endpoint reports durable state.'});}
  const [batch]=await sql`SELECT id,status,stage,logs,checkpoint,updated_at FROM discovery.acquisition_jobs WHERE checkpoint->>'kind'='batch' ORDER BY created_at DESC LIMIT 1`;
  const [inventory]=await sql`SELECT count(*)::int AS saved,count(*) FILTER(WHERE status='approved')::int AS approved FROM discovery.prospects`;
  if(!batch)return res.json({jobs:[],inventory});
  const [counts]=await sql`SELECT count(*)::int AS candidates,count(*) FILTER(WHERE status='succeeded' AND prospect_id IS NOT NULL)::int AS completed,count(*) FILTER(WHERE status='queued')::int AS queued,count(*) FILTER(WHERE status='running')::int AS researching,count(*) FILTER(WHERE status='blocked')::int AS blocked,count(*) FILTER(WHERE status='failed')::int AS failed FROM discovery.acquisition_jobs WHERE checkpoint->>'batch_id'=${String(batch.id)}`;
  return res.json({jobs:[batch],inventory,counts,target:Number(batch.checkpoint.target||25)});
 }catch(e){return res.status(500).json({error:'Acquisition status unavailable'});}
}
