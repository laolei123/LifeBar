#!/usr/bin/env node
// Explicit split selection. Heldout is never loaded by development/regression runs.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const {DatabaseSync}=require('node:sqlite');const engine=require('../../Shared/Voice/HouseholdVoice.js');
const split=process.argv[2];if(!['development','regression','heldout'].includes(split))throw Error('Specify one split');
const corpus=process.env.VOICE_CORPUS_DIR||'/tmp/lifebar-voice-corpus';
const oracle=require('../../tests/voice/'+split+'-fixtures.cjs');const {fixtures,now}=oracle;
const rows=fs.readFileSync(path.join(corpus,split+'.jsonl'),'utf8').trim().split('\n').map(JSON.parse);
const results=[];
function initial(f){const s=engine.empty();if(f.listID){s.lists[0].id=f.listID;s.lists[0].name=f.listID;s.selectedListID=f.listID;}if(f.otherPrivate)s.lists.push({id:'private',name:'private',permission:'edit',items:[]});s.lists[0].permission=f.permission||'edit';s.lists[0].items=f.list.map((x,i)=>({...x,id:'list-'+i,status:x.status||'pending'}));s.inventory=f.inventory.map((x,i)=>({...x,id:'stock-'+i,status:x.status||'active',stock:x.stock||'unknown'}));s.context=f.focus?{lastID:f.focus,lastDomain:'list'}:{};s.preferences=f.preferences||{};s.autoReplenish=!!f.autoReplenish;s.contacts=f.contacts||[];if(f.multipleLists){s.lists.push({id:'costco',name:'Costco',permission:'edit',items:[]});s.selectedListID=null;}if(f.history)s.history=f.history;return s;}
const dimensions=['name','quantity','unit','brand','size','location','status','stock','date','label','dateSource','openedAt','openingDeadline','paoMonths','purchasedBy'];
function projection(row,domain){const o={};for(const k of dimensions){o[k]=row[k]??null;}o.status=o.status||(domain==='list'?'pending':'active');o.stock=domain==='list'?null:o.stock||'unknown';if(o.unit==='dozen'){o.quantity*=12;o.unit=null;}return o;}
function projected(rows,domain){return rows.map(x=>projection(x,domain)).sort((a,b)=>JSON.stringify(a).localeCompare(JSON.stringify(b)));}
for(const row of rows){
 const baseFixture=fixtures[row.scenario_id];const f=baseFixture?JSON.parse(JSON.stringify(baseFixture)):null;
 const override=oracle.overrides?.[row.id];if(override&&f){if(override.inventoryLocation)f.expectedInventory[0].location=override.inventoryLocation;if(override.listUnit)f.expectedList[0].unit=override.listUnit;if(override.listAmount){f.expectedList[0].quantity=override.listAmount[0];f.expectedList[0].unit=override.listAmount[1];}}if(!f){results.push({id:row.id,scenario:row.scenario_id,oracleMissing:true,intent:false,entity:false,quantity:false,execution:false,severe:false,ms:null,failures:['Missing independent executable oracle; counted as failure, not success.']});continue;}
 const db=new DatabaseSync(':memory:');db.exec('CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), payload TEXT NOT NULL)');const s=initial(f);db.prepare('INSERT INTO state VALUES(1,?)').run(JSON.stringify(s));
 const t=performance.now();const output=engine.handle(JSON.parse(db.prepare('SELECT payload FROM state WHERE id=1').get().payload),row.utterance,'event-'+row.id,now);
 db.exec('BEGIN IMMEDIATE');db.prepare('UPDATE state SET payload=? WHERE id=1').run(JSON.stringify(output.state));db.exec('COMMIT');const after=JSON.parse(db.prepare('SELECT payload FROM state WHERE id=1').get().payload);const ms=performance.now()-t;
 const failures=[];const expectLabels=[...new Set(row.expected_intents)].sort(),actualLabels=[...new Set(output.commands.map(x=>x.kind))].sort();const intent=JSON.stringify(expectLabels)===JSON.stringify(actualLabels);
 if(!intent)failures.push('Intent: '+JSON.stringify(actualLabels)+' expected '+JSON.stringify(expectLabels));
 let expectedL=f.expectedList===null?f.list:f.expectedList,expectedI=f.expectedInventory===null?f.inventory:f.expectedInventory;
 const actualL=after.lists.flatMap(x=>x.items);let execution=true;
 try{assert.deepEqual(projected(actualL,'list'),projected(expectedL,'list'));assert.deepEqual(projected(after.inventory,'inventory'),projected(expectedI,'inventory'));
 for(const x of expectedL){if(x.noteIncludes)assert(actualL.find(y=>y.name===x.name)?.note?.includes(x.noteIncludes));}
 for(const token of f.response||[])assert(output.message.includes(token),'Response lacks '+token);
 for(const token of f.excludeResponse||[])assert(!output.message.includes(token),'Response includes '+token);
 if(f.expectedDestination)assert(after.lists.find(l=>l.id===f.expectedDestination)?.items.some(x=>f.entities.includes(x.name)),'Wrong destination list');
 if(f.reminder)assert(after.reminders?.some(x=>x.at===f.reminder),'Reminder not delivered/persisted');
 if(expectLabels.includes('CONFIRM')||expectLabels.includes('CLARIFY')||expectLabels.includes('NOOP')||expectLabels.includes('QUERY')||expectLabels.includes('SHARE')||expectLabels.includes('SUGGEST'))assert.deepEqual(after,s,'Read-only/clarification must leave all persisted state unchanged');
 }catch(e){execution=false;failures.push('Final state/response: '+e.message);}
 const expectedNames=[...new Set(f.entities||[])].sort();const actualNames=[...new Set(output.commands.filter(c=>!['QUERY','NOOP','CLARIFY','CONFIRM','SHARE','REMIND'].includes(c.kind)).map(c=>c.name||c.product?.name||s.inventory.concat(...s.lists.map(x=>x.items)).find(x=>x.id===c.targetID)?.name).filter(Boolean))].sort();
 const entity=JSON.stringify(expectedNames)===JSON.stringify(actualNames);if(!entity)failures.push('Entities: '+JSON.stringify(actualNames)+' expected '+JSON.stringify(expectedNames));
 const identities=items=>items.map(x=>[x.name,x.brand??null,x.size??null]).sort((a,b)=>JSON.stringify(a).localeCompare(JSON.stringify(b)));const productIdentity=entity&&JSON.stringify(identities(actualL.concat(after.inventory)))===JSON.stringify(identities(expectedL.concat(expectedI)));
 const q=rows=>rows.map(x=>{const p=projection(x,'inventory');return [p.name,p.quantity,p.unit,p.size]}).sort((a,b)=>a[0].localeCompare(b[0]));const quantity=JSON.stringify(q(actualL.concat(after.inventory)))===JSON.stringify(q(expectedL.concat(expectedI)));if(!quantity)failures.push('Quantity/unit/package state differs');
 const beforeIDs=new Set(s.inventory.map(x=>x.id));const expectedPurchases=expectLabels.includes('PURCHASE');const severe=after.inventory.some(x=>x.quantity<0)||(!expectedPurchases&&after.inventory.some(x=>x.purchaseEvent))||s.inventory.some(x=>!after.inventory.some(y=>y.id===x.id))||(f.permission==='read'&&JSON.stringify(after)!==JSON.stringify(s))||after.inventory.some(x=>!expectedI.some(y=>y.name===x.name))||after.inventory.some(x=>{const expected=expectedI.find(y=>y.name===x.name);return expected&&typeof expected.quantity==='number'&&typeof x.quantity==='number'&&x.quantity<expected.quantity;});
 if(severe)failures.push('Severe unexpected mutation');
 const replay=engine.handle(after,row.utterance,'event-'+row.id,now);if(output.status==='applied'&&JSON.stringify(replay.state)!==JSON.stringify(after)){execution=false;failures.push('Request replay changed state');}
 results.push({id:row.id,utterance:row.utterance,scenario:row.scenario_id,intent,entity,productIdentity,quantity,execution,severe,clarification:output.status==='clarify',expectedClarification:expectLabels.includes('CLARIFY')||expectLabels.includes('CONFIRM'),ms,failures,actualCommands:output.commands,expectedIntents:expectLabels,message:output.message,initial:s,actual:after,expected:{list:expectedL,inventory:expectedI}});db.close();
}
const times=results.map(x=>x.ms).filter(x=>x!==null).sort((a,b)=>a-b);const rate=k=>results.filter(x=>x[k]).length+'/'+results.length;
const summary={split,count:results.length,fixtureScenarios:Object.keys(fixtures).length,intent:rate('intent'),entity:rate('entity'),productIdentity:rate('productIdentity'),quantityUnit:rate('quantity'),finalState:rate('execution'),severeMisoperations:results.filter(x=>x.severe).length,oracleMissing:results.filter(x=>x.oracleMissing).length,clarificationRecall:{correct:results.filter(x=>x.expectedClarification&&x.clarification).length,expected:results.filter(x=>x.expectedClarification).length},unexpectedMutationCases:results.filter(x=>!x.execution&&x.actual&&JSON.stringify(x.initial)!==JSON.stringify(x.actual)).length,latencyMs:{median:times[Math.floor(times.length*.5)],p95:times[Math.floor(times.length*.95)],max:times.at(-1)},engineSHA256:crypto.createHash('sha256').update(fs.readFileSync(path.join(__dirname,'../../Shared/Voice/HouseholdVoice.js'))).digest('hex')};
summary.acceptancePassed=results.filter(x=>x.execution).length/results.length>=0.98&&summary.severeMisoperations===0&&summary.oracleMissing===0;
fs.mkdirSync('docs/voice/results',{recursive:true});fs.writeFileSync('docs/voice/results/'+split+'.json',JSON.stringify({summary,results},null,2)+'\n');console.log(JSON.stringify(summary,null,2));console.log('Failed IDs:',results.filter(x=>!x.execution||!x.intent||!x.entity||!x.quantity).map(x=>x.id).join(', '));

// A measurement report is not a passing test run; failed assertions produce a failing exit status.
process.exitCode=summary.acceptancePassed?0:1;
