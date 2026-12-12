import contract from '../../../Shared/Voice/VoicePlanV2.js';
import { PROMPT_VERSION, SYSTEM_PROMPT } from './prompt.ts';
export interface Usage { input: number | null; cached: number | null; output: number | null; reasoning: number | null }
export interface Completion { plan: unknown; provider: 'gemini'|'openai'; model: string; reportedModel?: string | null; usage: Usage; latencyMs: number; requestID: string | null }
export interface PlanImage { imageBase64:string; mimeType:'image/jpeg'|'image/png'|'image/webp' }
export interface LLMProvider { readonly name: string; readonly model: string; propose(context: unknown, signal: AbortSignal, images?:PlanImage[]): Promise<Completion> }
export class LLMError extends Error { constructor(public code: string, public retryable: boolean, public usage: Usage | null = null) { super(code); } }
const count = (n: unknown): number | null => typeof n==='number'&&Number.isSafeInteger(n)&&n>=0?n:null;
async function responseJSON(response: Response): Promise<any> {
 if(!response.ok)throw new LLMError(response.status===401||response.status===403?'PROVIDER_AUTH':'PROVIDER_HTTP_'+response.status,response.status===429||response.status===408||response.status>=500);
 const reader=response.body?.getReader();if(!reader)throw new LLMError('EMPTY_RESPONSE',true);
 const chunks: Uint8Array[]=[];let size=0;
 try { while(true){const part=await reader.read();if(part.done)break;size+=part.value.byteLength;if(size>512*1024)throw new LLMError('RESPONSE_TOO_LARGE',true);chunks.push(part.value);} } finally { await reader.cancel(); }
 const bytes=new Uint8Array(size);let offset=0;for(const c of chunks){bytes.set(c,offset);offset+=c.byteLength;}
 try{return JSON.parse(new TextDecoder().decode(bytes));}catch{throw new LLMError('INVALID_JSON',true);}
}
export class GeminiLLM implements LLMProvider {
 readonly name='gemini';
 constructor(private key: string,readonly model: string,private http: typeof fetch=fetch){}
 async propose(context: unknown,signal: AbortSignal,images:PlanImage[]=[]):Promise<Completion>{
  if(!this.key||!this.model)throw new LLMError('GEMINI_NOT_CONFIGURED',false);
  const start=performance.now();const response=await this.http(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(this.model)}:generateContent`,{method:'POST',redirect:'error',signal,headers:{'Content-Type':'application/json','x-goog-api-key':this.key},body:JSON.stringify({systemInstruction:{parts:[{text:SYSTEM_PROMPT}]},contents:[{role:'user',parts:[{text:JSON.stringify(context)},...images.map(x=>({inlineData:{mimeType:x.mimeType,data:x.imageBase64}}))]}],generationConfig:{responseMimeType:'application/json',responseJsonSchema:contract.schema,maxOutputTokens:8192}})});
  const data=await responseJSON(response);const candidate=data.candidates?.[0];const u=data.usageMetadata||{};const usage={input:count(u.promptTokenCount),cached:count(u.cachedContentTokenCount),output:count(u.candidatesTokenCount),reasoning:count(u.thoughtsTokenCount)};
  if(candidate?.finishReason!=='STOP')throw new LLMError('GEMINI_INCOMPLETE_OR_REFUSED',true,usage);
  const text=candidate.content?.parts?.filter((p:any)=>!p.thought).map((p:any)=>p.text||'').join('');
  let plan;try{plan=JSON.parse(text);}catch{throw new LLMError('INVALID_STRUCTURED_JSON',true,usage);}
  return {plan,provider:'gemini',model:this.model,reportedModel:typeof data.modelVersion==='string'?data.modelVersion:null,usage,latencyMs:performance.now()-start,requestID:response.headers.get('x-request-id')};
 }
}
export class OpenAILLM implements LLMProvider {
 readonly name='openai';
 constructor(private key:string,readonly model:string,private http:typeof fetch=fetch){}
 async propose(context:unknown,signal:AbortSignal,images:PlanImage[]=[]):Promise<Completion>{
  if(!this.key||!this.model)throw new LLMError('OPENAI_NOT_CONFIGURED',false);
  const start=performance.now();const response=await this.http('https://api.openai.com/v1/chat/completions',{method:'POST',redirect:'error',signal,headers:{'Content-Type':'application/json',Authorization:`Bearer ${this.key}`},body:JSON.stringify({model:this.model,max_completion_tokens:8192,response_format:{type:'json_schema',json_schema:{name:'household_voice_plan_v2',strict:true,schema:contract.schema}},messages:[{role:'system',content:SYSTEM_PROMPT},{role:'user',content:images.length?[{type:'text',text:JSON.stringify(context)},...images.map(x=>({type:'image_url',image_url:{url:'data:'+x.mimeType+';base64,'+x.imageBase64}}))]:JSON.stringify(context)}]})});
  const data=await responseJSON(response);const c=data.choices?.[0];const u=data.usage||{};const usage={input:count(u.prompt_tokens),cached:count(u.prompt_tokens_details?.cached_tokens),output:count(u.completion_tokens),reasoning:count(u.completion_tokens_details?.reasoning_tokens)};if(c?.finish_reason!=='stop'||c.message?.refusal)throw new LLMError('OPENAI_INCOMPLETE_OR_REFUSED',true,usage);
  let plan;try{plan=JSON.parse(c.message.content);}catch{throw new LLMError('INVALID_STRUCTURED_JSON',true,usage);}
  return {plan,provider:'openai',model:this.model,reportedModel:typeof data.model==='string'?data.model:null,usage,latencyMs:performance.now()-start,requestID:response.headers.get('x-request-id')};
 }
}
export interface Attempt {provider:string;model:string;latencyMs:number;status:string;usage:Usage|null}
export async function planWithFallback(context:any,providers:LLMProvider[],timeoutMs=12000,totalMs=25000){
 const attempts:Attempt[]=[];const started=performance.now();
 for(const provider of providers.slice(0,2)){
  const budget=Math.min(timeoutMs,totalMs-(performance.now()-started));if(budget<=0)break;
  const controller=new AbortController();let timer: ReturnType<typeof setTimeout>|undefined;const t=performance.now();let completion:Completion|undefined;
  try{
   completion=await Promise.race([provider.propose(context,controller.signal),new Promise<never>((_,reject)=>{timer=setTimeout(()=>{controller.abort();reject(new LLMError('TIMEOUT',true));},budget);})]);
   try{contract.validate(completion.plan,context);}catch{throw new LLMError('INVALID_PLAN',true);}
   attempts.push({provider:provider.name,model:provider.model,latencyMs:performance.now()-t,status:'ok',usage:completion.usage});
   return {plan:completion.plan,meta:{promptVersion:PROMPT_VERSION,provider:completion.provider,model:completion.model,reportedModel:completion.reportedModel??null,attempts,latencyMs:performance.now()-started}};
  }catch(error){const e=error instanceof LLMError?error:new LLMError('PROVIDER_NETWORK',true);attempts.push({provider:provider.name,model:provider.model,latencyMs:performance.now()-t,status:e.code,usage:completion?.usage??e.usage??null});if(!e.retryable)break;}
  finally{if(timer)clearTimeout(timer);controller.abort();}
 }
 throw Object.assign(new LLMError('LLM_UNAVAILABLE',true),{attempts});
}
