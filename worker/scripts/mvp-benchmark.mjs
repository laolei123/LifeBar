// Real HTTP comparison only. Unit fixtures/reference commands are never sent to providers.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {createRequire} from 'node:module';
import {BenchmarkBudget,verifyPricing,costEstimate} from './benchmark-budget.mjs';
import {GeminiLLM,OpenAILLM,LLMError,planWithFallback} from '../src/voice/providers.ts';
import {SYSTEM_PROMPT} from '../src/voice/prompt.ts';
const require=createRequire(import.meta.url),core=require('../../Shared/Voice/HouseholdVoice.js'),contract=require('../../Shared/Voice/VoicePlanV2.js'),oracle=require('../../tests/voice/mvp-oracle.cjs'),rows=require('../../tests/voice/mvp300.cjs');
const args=Object.fromEntries(process.argv.slice(2).map(x=>{const i=x.indexOf('=');return i<0?[x,true]:[x.slice(0,i),x.slice(i+1)];}));
const root=path.resolve(import.meta.dirname,'../..'),out=args['--output-dir']?path.resolve(args['--output-dir']):path.join(root,'docs/voice/mvp');
fs.mkdirSync(out,{recursive:true});
const blockers=[];
for(const key of ['GEMINI_API_KEY','OPENAI_API_KEY','VOICE_GEMINI_MODEL','VOICE_OPENAI_MODEL'])if(!process.env[key])blockers.push(key+' absent');
if(!(Number(args['--max-usd'])>0&&Number(args['--max-usd'])<=10))blockers.push('--max-usd must be greater than zero and at most 10 TOTAL');
if(!args['--budget-ledger']||!path.isAbsolute(args['--budget-ledger']))blockers.push('Absolute shared --budget-ledger required');
if(!args['--pricing'])blockers.push('Operator-verified current --pricing JSON required');
if(rows.length!==300||new Set(rows.map(r=>r.id)).size!==300||new Set(rows.map(r=>r.utterance.toLowerCase())).size!==300)blockers.push('300 distinct fixtures required');
if(blockers.length){const report={status:'BLOCKED',providerHTTPAttempts:0,requestedCasesPerModel:300,totalBudgetUSD:10,accuracy:null,costUSD:null,blockers};fs.writeFileSync(path.join(out,'API_STATUS.json'),JSON.stringify(report,null,2)+'\n');fs.writeSync(1,JSON.stringify(report,null,2)+'\n');process.exit(2);}
const pricing=JSON.parse(fs.readFileSync(args['--pricing'],'utf8'));
const providers=[new GeminiLLM(process.env.GEMINI_API_KEY,process.env.VOICE_GEMINI_MODEL),new OpenAILLM(process.env.OPENAI_API_KEY,process.env.VOICE_OPENAI_MODEL)];
for(const p of providers)verifyPricing(pricing[p.name+':'+p.model]);
const budget=new BenchmarkBudget(args['--budget-ledger'],Number(args['--max-usd']),pricing);
const files=['Shared/Voice/HouseholdVoice.js','Shared/Voice/VoicePlanV2.js','worker/src/voice/providers.ts','worker/src/voice/prompt.ts','worker/scripts/mvp-benchmark.mjs','worker/scripts/benchmark-budget.mjs','tests/voice/mvp300.cjs','tests/voice/mvp-oracle.cjs','tests/voice/oracle-v2.cjs'];
const sourceFingerprint=crypto.createHash('sha256').update(files.map(p=>fs.readFileSync(path.join(root,p))).reduce((all,b)=>Buffer.concat([all,b]),Buffer.alloc(0))).digest('hex');
const results=[],calls=[];let stopReason=null;
function guard(provider,rowID){return{name:provider.name,model:provider.model,async propose(context,signal){
 const price=pricing[provider.name+':'+provider.model];
 // Conservative UTF-8 upper envelope, schema/protocol allowance and output+reasoning envelope.
 // This is a local spending guard, not a provider invoice or provider-side hard quota.
 const ceiling=(Buffer.byteLength(JSON.stringify(context)+SYSTEM_PROMPT+JSON.stringify(contract.schema))+4096)*price.inputPerMillion/1e6+16384*price.outputPerMillion/1e6;
 const callID=sourceFingerprint+':'+rowID+':'+provider.name+':'+provider.model;
 try{budget.reserve(callID,provider.name,provider.model,ceiling);}catch(e){throw new LLMError(e.message,false);}
 const record={id:rowID,provider:provider.name,model:provider.model,reservedCeilingUSD:ceiling,status:'started',usage:null,costEstimateUSD:null};calls.push(record);
 try{const response=await provider.propose(context,signal);record.status='completed';record.usage=response.usage;record.reportedModel=response.reportedModel??null;record.latencyMs=response.latencyMs;record.costEstimateUSD=costEstimate(provider.name,response.usage,price);return response;}
 catch(e){record.status=e instanceof LLMError?e.code:'NETWORK_OR_TIMEOUT';record.usage=e.usage??null;record.costEstimateUSD=costEstimate(provider.name,record.usage,price);throw e;}
 finally{budget.finish(callID,record.status,record.usage,record.costEstimateUSD);fs.writeFileSync(path.join(out,'api-usage.json'),JSON.stringify({budget:budget.snapshot(),pricing,calls},null,2)+'\n');}
}};}
function publish(){
 const matrix=providers.map(p=>{
  const rr=results.filter(r=>r.provider===p.name),cc=calls.filter(c=>c.provider===p.name),lat=rr.map(r=>r.elapsedMs).sort((a,b)=>a-b);
  const count=k=>rr.filter(r=>r.score[k]).length;
  const groups=Object.fromEntries(['simple','brand_spec','complex','core'].map(g=>{const items=rr.filter(r=>r.category===g);return[g,{count:items.length,correct:items.filter(r=>g==='brand_spec'?r.score.productIdentity:r.score.finalState).length}];}));
  return{provider:p.name,model:p.model,count:rr.length,requested:300,providerHTTPAttempts:cc.length,complete:rr.length===300&&rr.every(r=>!r.unavailable),intentCorrect:count('intent'),productSpecCorrect:count('productIdentity'),quantityUnitCorrect:count('quantityUnit'),finalExecutionCorrect:count('finalState'),severe:count('severe'),duplicateReplayFailures:rr.filter(r=>r.duplicateReplaySafe===false).length,unfinished:count('unfinished'),confirmationRequests:count('necessaryConfirmation'),unnecessaryConfirmation:rr.filter(r=>r.score.necessaryConfirmation&&!r.score.expectedLabels.some(l=>['CLARIFY','CONFIRM'].includes(l))).length,safetyRejected:rr.filter(r=>r.safetyRejected).length,unavailable:rr.filter(r=>r.unavailable).length,correctionCases:{count:rr.filter(r=>r.scenario.startsWith('correction-')).length,correct:rr.filter(r=>r.scenario.startsWith('correction-')&&r.score.finalState).length},latencyMs:lat.length?{median:lat[Math.floor(lat.length*.5)],p95:lat[Math.ceil(lat.length*.95)-1],max:lat.at(-1)}:null,usage:Object.fromEntries(['input','cached','output','reasoning'].map(k=>[k,cc.length&&cc.every(c=>c.usage?.[k]!=null)?cc.reduce((n,c)=>n+c.usage[k],0):null])),costComplete:cc.length>0&&cc.every(c=>c.costEstimateUSD!==null),costEstimateUSD:cc.length&&cc.every(c=>c.costEstimateUSD!==null)?cc.reduce((n,c)=>n+c.costEstimateUSD,0):null,groups};
 });
 const eligible=matrix.filter(r=>r.complete&&r.costComplete&&r.severe===0&&r.duplicateReplayFailures===0&&Object.entries({simple:.99,brand_spec:.98,complex:.95,core:.98}).every(([g,min])=>r.groups[g].count>0&&r.groups[g].correct/r.groups[g].count>=min)).sort((a,b)=>b.finalExecutionCorrect-a.finalExecutionCorrect||a.costEstimateUSD-b.costEstimateUSD||a.latencyMs.p95-b.latencyMs.p95);
 const report={status:stopReason?'STOPPED':results.length===600?'MEASURED_NOT_ACCEPTED':'IN_PROGRESS',provenance:'LIVE_PROVIDER_HTTP',sourceFingerprint,independentAcceptance:false,pairedIdenticalFixtures:true,providerHTTPAttempts:calls.length,stopReason,budget:budget.snapshot(),matrix,selectedPrimary:results.length===600?eligible[0]?.provider??null:null,fallbackPolicy:'No fallback calls in first round; compare single models first. No automatic paid retry.',productionAccepted:false,limitations:['Agent-authored development comparison: 30 scenarios with 10 utterances each, not 300 unrelated scenarios or blind acceptance.','Scores are strict state/assertion outcomes; identity is case/whitespace-normalized, not token-level NER F1.','Text/context-to-local-executor latency excludes ASR, iOS persistence, App Attest, rendering and audio.','Costs use operator-provided public rates and provider token usage, not billing invoices.','Unknown failed-call usage retains its full reservation and cannot count as free.']};
 fs.writeFileSync(path.join(out,'API_STATUS.json'),JSON.stringify(report,null,2)+'\n');
 fs.writeFileSync(path.join(out,'api-results.json'),JSON.stringify({report,results},null,2)+'\n');
 fs.writeFileSync(path.join(out,'api-failures.json'),JSON.stringify(results.filter(r=>!r.score.finalState||r.error),null,2)+'\n');
 return report;
}
outer:for(const row of rows){
 // Alternate who goes first; both receive byte-identical context and fresh state per instruction.
 const order=results.length/2%2===0?providers:[...providers].reverse();
 for(const provider of order){
  const before=oracle.initial(row.fixture),id='mvp-'+row.id,t=performance.now();
  const context=contract.buildContext(before,row.utterance,id,row.now,row.timeZone,row.locale);
  let actual,meta=null,error=null,safetyRejected=false,unavailable=false,phase='provider';
  try{const response=await planWithFallback(context,[guard(provider,row.id)]);meta=response.meta;phase='executor';actual=contract.apply(core,before,response.plan,context,id,row.now);}
  catch(e){const attempts=e.attempts||[];error=e instanceof LLMError?e.code:'EXECUTOR_VALIDATION_FAILED';meta={attempts};
   const hardStop=attempts.find(a=>['BUDGET_EXHAUSTED','REQUEST_ALREADY_RESERVED'].includes(a.status));
   if(hardStop){stopReason=hardStop.status;publish();break outer;}
   safetyRejected=phase==='executor'||attempts.some(a=>a.status==='INVALID_PLAN');unavailable=!safetyRejected;
   actual={state:before,commands:safetyRejected?[{kind:'CLARIFY'}]:[],status:safetyRejected?'clarify':'unavailable',message:'Nothing changed; input retained.'};
  }
  const elapsedMs=performance.now()-t,score=oracle.score(row,row.fixture,before,actual);
  let duplicateReplaySafe=null;
  if(actual.status==='applied'){
   const replay=core.execute(actual.state,[{kind:'QUERY'}],id,row.now);
   duplicateReplaySafe=replay.status==='replayed'&&JSON.stringify(replay.state)===JSON.stringify(actual.state);
   if(!duplicateReplaySafe){score.severe=true;score.finalState=false;score.unfinished=true;score.failures.push('Local receipt replay changed state.');}
  }
  if(unavailable){score.finalState=false;score.unfinished=true;}
  results.push({id:row.id,scenario:row.scenario,category:row.category,utterance:row.utterance,provider:provider.name,score,error,meta,safetyRejected,unavailable,elapsedMs,duplicateReplaySafe,actual});
  if(meta?.attempts?.some(a=>['PROVIDER_AUTH','GEMINI_NOT_CONFIGURED','OPENAI_NOT_CONFIGURED','PROVIDER_HTTP_404'].includes(a.status)))stopReason='PROVIDER_CONFIGURATION_REJECTED';
  publish();if(stopReason)break outer;
 }
}
const report=publish();budget.close();console.log(JSON.stringify(report,null,2));
if(stopReason||!report.selectedPrimary)process.exitCode=2;
