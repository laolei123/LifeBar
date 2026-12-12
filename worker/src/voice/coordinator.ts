import contract from '../../../Shared/Voice/VoicePlanV2.js';
import { digest } from '../http';
import { DurableQuotaService } from '../quota';
import type { Env, Identity, Quota } from '../types';
import { GeminiLLM, OpenAILLM, planWithFallback, type LLMProvider, type PlanImage } from './providers';
interface RecordValue { hash:string; state:'pending'|'done'|'failed'; expires:number; result?:unknown; quota?:Quota }
/** Verified-device+event generation receipts, not household database mutations. */
export class VoicePlanCoordinator {
 private pending=new Map<string,{hash:string;promise:Promise<Response>}>();
 constructor(private state:DurableObjectState,private env:Env){}
 async fetch(request:Request):Promise<Response>{
  const input=await request.json() as {context:any;identity:Identity;images?:PlanImage[];endpoint?:'vision'|'nl'};
  try{contract.validateContext(input.context);}catch{return Response.json({error:{code:'INVALID_CONTEXT'}},{status:400});}
  if(!input.identity||!['free','pro'].includes(input.identity.tier)||typeof input.identity.deviceId!=='string')return new Response(null,{status:403});
  const key='plan:'+input.context.requestID;
  const hash=await digest(new TextEncoder().encode(JSON.stringify({context:input.context,images:input.images||[],endpoint:input.endpoint||'nl'})));
  const active=this.pending.get(key);
  if(active){if(active.hash!==hash)return Response.json({error:{code:'REQUEST_ID_CONFLICT'}},{status:409});return (await active.promise).clone();}
  const promise=this.run(key,hash,input.context,input.identity,input.images||[],input.endpoint||'nl');this.pending.set(key,{hash,promise});
  try{return (await promise).clone();}finally{this.pending.delete(key);}
 }
 private async run(key:string,hash:string,context:any,identity:Identity,images:PlanImage[],endpoint:'vision'|'nl'){
  const cached=await this.state.storage.transaction(async tx=>{
   const row=await tx.get<RecordValue>(key);if(row&&row.expires>Date.now())return row;
   await tx.put(key,{hash,state:'pending',expires:Date.now()+86400000} satisfies RecordValue);return null;
  });
  if(cached){if(cached.hash!==hash)return Response.json({error:{code:'REQUEST_ID_CONFLICT'}},{status:409});
   if(cached.state==='done')return Response.json(cached.result);
   return Response.json({error:{code:cached.state==='failed'?'PREVIOUS_ATTEMPT_FAILED':'REQUEST_IN_PROGRESS',message:'Retain input. Explicit retry needs a new planning attempt ID.'}},{status:409});
  }
  let quota:Quota|undefined;
  try{
   quota=await new DurableQuotaService(this.env).reserve(identity,endpoint);
   const primary=this.env.VOICE_PRIMARY_PROVIDER;
   if(!['gemini','openai'].includes(primary||''))throw Error('MODEL_SELECTION_NOT_CONFIGURED');
   const providers:Record<string,LLMProvider>={gemini:new GeminiLLM(this.env.GEMINI_API_KEY,this.env.VOICE_GEMINI_MODEL||''),openai:new OpenAILLM(this.env.OPENAI_API_KEY,this.env.VOICE_OPENAI_MODEL||'')};
   const order=primary==='gemini'?[providers.gemini!,providers.openai!]:[providers.openai!,providers.gemini!];
   const result=await planWithFallback(context,order.map(provider=>({name:provider.name,model:provider.model,propose:(c:unknown,s:AbortSignal)=>provider.propose(c,s,images)})));
   const body={...result,quota};
   await this.state.storage.put(key,{hash,state:'done',expires:Date.now()+86400000,result:body,quota} satisfies RecordValue);
   await this.state.storage.setAlarm(Date.now()+86400000);
   return Response.json(body);
  }catch{
   await this.state.storage.put(key,{hash,state:'failed',expires:Date.now()+86400000,quota} satisfies RecordValue);
   await this.state.storage.setAlarm(Date.now()+86400000);
   return Response.json({error:{code:'LLM_UNAVAILABLE',message:'Planning failed. Input is preserved; no household operation ran.'},quota},{status:502});
  }
 }
 async alarm(){const records=await this.state.storage.list<RecordValue>({prefix:'plan:'});let next=Infinity;for(const [key,value]of records)if(value.expires<=Date.now())await this.state.storage.delete(key);else next=Math.min(next,value.expires);if(Number.isFinite(next))await this.state.storage.setAlarm(next);}
}
