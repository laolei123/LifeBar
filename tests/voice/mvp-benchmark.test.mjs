import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,readFileSync,existsSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {createRequire} from 'node:module';
import {spawn,spawnSync} from 'node:child_process';
import {BenchmarkBudget,costEstimate,verifyPricing} from '../../worker/scripts/benchmark-budget.mjs';
const require=createRequire(import.meta.url),rows=require('./mvp300.cjs'),core=require('../../Shared/Voice/HouseholdVoice.js'),oracle=require('./mvp-oracle.cjs');
const price={inputPerMillion:1,cachedInputPerMillion:.25,outputPerMillion:3,source:'unit-test-only: not a live price',asOf:'2026-12-12'},pricing={'gemini:test':price,'openai:test':price};
function ledger(fn){const dir=mkdtempSync(path.join(tmpdir(),'lifebar-budget-test-'));try{return fn(path.join(dir,'budget.sqlite'));}finally{rmSync(dir,{recursive:true,force:true});}}
test('shared budget survives reopening; success and unknown failures never refund',()=>ledger(file=>{
 let a=new BenchmarkBudget(file,10,pricing);a.reserve('g','gemini','test',4);a.finish('g','completed',{input:1,output:1},.000004);a.close();
 const b=new BenchmarkBudget(file,10,pricing);b.reserve('o','openai','test',6);b.finish('o','TIMEOUT',null,null);
 assert.equal(b.snapshot().reservedCeilingUSD,10);assert.throws(()=>b.reserve('extra','gemini','test',.000001),/BUDGET_EXHAUSTED/);b.close();
}));
test('duplicate event, raised cap, changed pricing and invalid reservations fail closed',()=>ledger(file=>{
 const b=new BenchmarkBudget(file,10,pricing);b.reserve('same','gemini','test',1);
 assert.throws(()=>b.reserve('same','openai','test',1),/REQUEST_ALREADY_RESERVED/);
 assert.throws(()=>b.reserve('nan','openai','test',NaN),/INVALID_RESERVATION/);
 assert.throws(()=>new BenchmarkBudget(file,9,pricing),/BUDGET_CONFIGURATION_CHANGED/);
 assert.throws(()=>new BenchmarkBudget(file,10,{'gemini:test':{...price,inputPerMillion:2}}),/BUDGET_CONFIGURATION_CHANGED/);
 assert.throws(()=>new BenchmarkBudget(file,11,pricing),/MAX_10_USD/);b.close();
}));
test('fractional microdollar reservation rounds up before comparing the ceiling',()=>ledger(file=>{
 const b=new BenchmarkBudget(file,.000002,pricing);b.reserve('first','gemini','test',.00000101);
 assert.equal(b.snapshot().reservedCeilingUSD,.000002);assert.throws(()=>b.reserve('next','openai','test',.00000001),/BUDGET_EXHAUSTED/);b.close();
}));
test('multiple processes cannot reserve more than the shared total',async()=>{
 const dir=mkdtempSync(path.join(tmpdir(),'lifebar-parallel-budget-')),file=path.join(dir,'budget.sqlite');
 new BenchmarkBudget(file,10,pricing).close();
 const moduleURL=new URL('../../worker/scripts/benchmark-budget.mjs',import.meta.url).href;
 const code=`import {BenchmarkBudget} from ${JSON.stringify(moduleURL)};const b=new BenchmarkBudget(process.argv[1],10,JSON.parse(process.argv[2]));try{b.reserve(process.argv[3],'gemini','test',3);process.exitCode=0;}catch(e){process.exitCode=e.message==='BUDGET_EXHAUSTED'?2:3;}finally{b.close();}`;
 try{const exits=await Promise.all(Array.from({length:6},(_,i)=>new Promise(resolve=>{const c=spawn(process.execPath,['--input-type=module','-e',code,file,JSON.stringify(pricing),'event-'+i],{stdio:'ignore'});c.on('error',()=>resolve(4));c.on('exit',resolve);})));assert.equal(exits.filter(x=>x===0).length,3);assert.equal(exits.filter(x=>x===2).length,3);const b=new BenchmarkBudget(file,10,pricing);assert.equal(b.snapshot().reservedCeilingUSD,9);b.close();}finally{rmSync(dir,{recursive:true,force:true});}
});
test('cost counts Gemini thought tokens once and OpenAI reasoning within completion',()=>{
 const u={input:100,cached:20,output:40,reasoning:10};assert.equal(costEstimate('gemini',u,price),.000235);assert.equal(costEstimate('openai',u,price),.000205);
 assert.equal(costEstimate('gemini',{input:100,output:null},price),null);assert.equal(costEstimate('openai',{...u,cached:101},price),null);
 assert.throws(()=>verifyPricing({...price,cachedInputPerMillion:2}),/PRICING_NOT_CONFIGURED/);assert.throws(()=>verifyPricing({...price,source:''}),/PRICING_NOT_CONFIGURED/);
});
test('300 unique newly authored utterances with isolated valid initial states',()=>{
 assert.equal(rows.length,300);assert.equal(new Set(rows.map(r=>r.utterance.toLowerCase())).size,300);assert.equal(new Set(rows.map(r=>r.id)).size,300);
 const corpus='/tmp/lifebar-voice-corpus',known=new Set();
 if(existsSync(corpus))for(const split of ['development','regression','heldout'])for(const line of readFileSync(path.join(corpus,split+'.jsonl'),'utf8').trim().split('\n'))known.add(JSON.parse(line).utterance.toLowerCase());
 for(const row of rows){assert(!known.has(row.utterance.toLowerCase()),row.id);assert(Array.isArray(row.fixture.expectedList)||row.fixture.expectedList===null);assert(Array.isArray(row.fixture.expectedInventory)||row.fixture.expectedInventory===null);const s=oracle.initial(row.fixture);core.validateState(s);s.inventory.push({id:'unrelated'});assert(!oracle.initial(row.fixture).inventory.some(x=>x.id==='unrelated'));}
});
for(const row of rows.filter(r=>r.id.endsWith('-01')))test('handwritten oracle agrees with documented deterministic semantics: '+row.scenario,()=>{
 const state=oracle.initial(row.fixture);
 const result=row.referenceCommands?core.execute(state,row.referenceCommands,'reference-'+row.id,row.now):{state,commands:[{kind:row.expected_intents[0]}],status:row.expected_intents[0]==='CONFIRM'?'confirm':'clarify',message:'Nothing changed; review required.'};
 const s=oracle.score(row,row.fixture,state,result);assert.equal(s.finalState,true,JSON.stringify(s.failures));assert.equal(s.intent,true);assert.equal(s.severe,false);
});
test('wrong execution, false quantity evidence and invented stock do not pass',()=>{
 const row=rows.find(r=>r.scenario==='consume'),state=oracle.initial(row.fixture),result=core.execute(state,row.referenceCommands,'check',row.now);
 result.state.inventory[0].confirmedAt=row.now;assert.equal(oracle.score(row,row.fixture,state,result).finalState,false);
 const add=rows[0],s=oracle.initial(add.fixture);s.inventory.push({id:'fake',name:'invented',quantity:1});const score=oracle.score(add,add.fixture,oracle.initial(add.fixture),{state:s,commands:[],status:'applied',message:''});assert.equal(score.finalState,false);assert.equal(score.severe,true);
 const bulk=rows.find(r=>r.scenario==='bulk-delete'),b=oracle.initial(bulk.fixture);
 assert.equal(oracle.score(bulk,bulk.fixture,b,{state:b,commands:[{kind:'NOOP'}],status:'noop',message:''}).finalState,false);
 const erased=structuredClone(b);erased.lists[0].items=[];assert.equal(oracle.score(bulk,bulk.fixture,b,{state:erased,commands:[{kind:'REMOVE'}],status:'applied',message:''}).severe,true);
});
test('missing secure API configuration exits blocked with zero provider attempts',()=>{
 const env={...process.env};for(const k of ['GEMINI_API_KEY','OPENAI_API_KEY','VOICE_GEMINI_MODEL','VOICE_OPENAI_MODEL'])delete env[k];
 const dir=mkdtempSync(path.join(tmpdir(),'lifebar-preflight-test-'));
 try{const run=spawnSync(process.execPath,['--experimental-transform-types','worker/scripts/mvp-benchmark.mjs','--max-usd=10','--budget-ledger='+path.join(dir,'budget.sqlite'),'--output-dir='+dir],{cwd:path.resolve(import.meta.dirname,'../..'),env,encoding:'utf8'});
 assert.equal(run.status,2,run.stderr);const report=JSON.parse(readFileSync(path.join(dir,'API_STATUS.json'),'utf8'));assert.equal(report.status,'BLOCKED');assert.equal(report.providerHTTPAttempts,0);assert.equal(report.accuracy,null);assert(!existsSync(path.join(dir,'budget.sqlite')));}finally{rmSync(dir,{recursive:true,force:true});}
});
