/* Provider-neutral structured contract and deterministic context/execution boundary.
   No semantic keyword rules. Model output is data; never executable code or storage access. */
(function(root){
'use strict';
const clone=x=>JSON.parse(JSON.stringify(x));
const nullable=type=>({type:[type,'null']});
const productSchema={type:'object',additionalProperties:false,required:['name','brand','size','quantity','unit','location'],properties:{name:{type:'string'},brand:nullable('string'),size:nullable('string'),quantity:nullable('number'),unit:nullable('string'),location:nullable('string')}};
const kinds=['ADD','UPDATE','REPLACE','REMOVE','NOTE','CHECK_LIST','UNCHECK_LIST','PURCHASE','STOCK_SET','STOCK_LOW','STOCK_OUT','STOCK_UNCERTAIN','STOCK_MOVE','CONSUME','DISCARD','OPEN','DATE_SET','DATE_CLEAR','QUERY','SUGGEST','UNDO'];
const purchaseSchema={type:'object',additionalProperties:false,required:['merchant','currency','unitPriceMinor','totalMinor','purchasedAt'],properties:{merchant:nullable('string'),currency:nullable('string'),unitPriceMinor:nullable('integer'),totalMinor:nullable('integer'),purchasedAt:nullable('string')}};
const operationSchema={type:'object',additionalProperties:false,required:['kind','listID','targetID','product','whole','date','dateLabel','note','queryIDs','certainty','basis','evidenceText','purchaseData'],properties:{purchaseData:{anyOf:[purchaseSchema,{type:'null'}]},kind:{type:'string',enum:kinds},listID:nullable('string'),targetID:nullable('string'),product:{anyOf:[productSchema,{type:'null'}]},whole:{type:'boolean'},date:nullable('string'),dateLabel:{type:['string','null'],enum:['bestBefore','useBy','expiration',null]},note:nullable('string'),queryIDs:{type:'array',items:{type:'string'}},certainty:{type:'string',enum:['certain','ambiguous']},evidenceText:{type:'string'},basis:{type:'string',enum:['explicit_plan','explicit_purchase','explicit_stock','explicit_consumption','explicit_opening','explicit_date','explicit_correction','query','suggestion']}}};
const schema={type:'object',additionalProperties:false,required:['version','requestID','revision','decision','clarification','operations'],properties:{version:{type:'integer',enum:[2]},requestID:{type:'string'},revision:{type:'integer'},decision:{type:'string',enum:['execute','clarify','confirm','noop']},clarification:nullable('string'),operations:{type:'array',items:operationSchema}}};
function exact(x,keys){if(!x||typeof x!=='object'||Array.isArray(x)||Object.keys(x).some(k=>!keys.includes(k))||keys.some(k=>!(k in x)))throw Error('Invalid structured object');}
function checkString(x,max=200){return typeof x==='string'&&x.trim().length>0&&x.length<=max;}
function buildContext(state,text,requestID,now,timeZone='UTC',locale='en-US'){
 if(!checkString(text,16000)||!checkString(requestID)||!Number.isFinite(Date.parse(now)))throw Error('Invalid voice request');
 // Lexical retrieval ranks data ONLY, never infers operations. Unknown coverage is explicit.
 const tokens=new Set(text.toLocaleLowerCase('en-US').split(/[^\p{L}\p{N}]+/u).filter(x=>x.length>2));
 const refs=new Set([state.context?.lastID,...(state.context?.referenceIDs||[])]);
 const aliases=Array.isArray(state.aliases)?state.aliases:[];
 for(const alias of aliases)if(typeof alias.name==='string'&&text.toLowerCase().includes(alias.name.toLowerCase()))refs.add(alias.targetID);
 const score=x=>(refs.has(x.id)?100:0)+[x.name,x.brand,x.size,x.location].filter(x=>typeof x==='string').flatMap(x=>x.toLowerCase().split(/[^\p{L}\p{N}]+/u)).filter(x=>tokens.has(x)).length;
 const eligible=(state.inventory||[]).filter(x=>score(x)>0).sort((a,b)=>score(b)-score(a)||a.id.localeCompare(b.id));
 const inventory=eligible.slice(0,20).map(x=>({id:x.id,name:x.name,brand:x.brand??null,size:x.size??null,quantity:x.quantity??null,unit:x.unit??null,location:x.location??null,status:x.status??'active',stock:x.stock??'unknown',quantityVerification:x.quantityVerification??'unknown',confirmedAt:x.confirmedAt??null,recordRevision:x.recordRevision??null,date:x.date??null,dateSource:x.dateSource??null}));
 const listRank=l=>(l.id===state.selectedListID?100:0)+(text.toLowerCase().includes(l.name.toLowerCase())?50:0)+(l.items.some(x=>refs.has(x.id))?25:0);
 const lists=[...(state.lists||[])].sort((a,b)=>listRank(b)-listRank(a)).slice(0,12).map(l=>({id:l.id,name:l.name,permission:l.permission,items:l.id===state.selectedListID||text.toLowerCase().includes(l.name.toLowerCase())||l.items.some(x=>refs.has(x.id))?[...l.items].sort((a,b)=>(score(b)+(!['purchased','checked'].includes(b.status)?10:0))-(score(a)+(!['purchased','checked'].includes(a.status)?10:0))).slice(0,40).map(x=>({id:x.id,name:x.name,brand:x.brand??null,size:x.size??null,quantity:x.quantity??null,unit:x.unit??null,status:x.status,purchasedBy:typeof x.purchasedBy==='string'&&text.toLowerCase().includes(x.purchasedBy.toLowerCase())?x.purchasedBy:null})):[]}));
 const recentPurchases=new Set((state.purchases||[]).slice(-4).map(x=>x.id));
 const purchases=(state.purchases||[]).filter(x=>(score(x)>0||recentPurchases.has(x.id))&&lists.some(l=>l.id===x.listID)).sort((a,b)=>score(b)-score(a)||b.recordedAt.localeCompare(a.recordedAt)).slice(0,12).map(x=>({id:x.id,name:x.name,brand:x.brand??null,size:x.size??null,quantity:x.quantity??null,unit:x.unit??null,location:x.location??null,status:'recorded',listID:x.listID,purchasedAt:x.purchasedAt??null,recordedAt:x.recordedAt}));
 const visible=new Set(inventory.map(x=>x.id).concat(lists.flatMap(l=>l.items.map(x=>x.id)),purchases.map(x=>x.id)));
 const preferences=Object.fromEntries(Object.entries(state.preferences||{}).filter(([name])=>name.toLowerCase().split(/\s+/).some(x=>tokens.has(x))).slice(0,10));
 const recent=(state.history||[]).slice(-4).map(x=>({eventID:x.eventID,summary:x.summary??null}));
 return {version:2,requestID,revision:state.revision,utterance:text,now,timeZone,locale,selectedListID:state.selectedListID??null,inventory,lists,purchases,context:{lastID:visible.has(state.context?.lastID)?state.context.lastID:null,lastDomain:state.context?.lastDomain??null},aliases:aliases.filter(x=>visible.has(x.targetID)).slice(0,20),preferences,recentOperations:recent,coverage:{inventoryTotal:state.inventory.length,inventoryIncluded:inventory.length,inventoryIncomplete:inventory.length<state.inventory.length,purchaseDataIncomplete:purchases.length<(state.purchases||[]).length,listDataIncomplete:state.lists.length>12||state.lists.some(l=>!lists.find(v=>v.id===l.id)||l.items.length>(lists.find(v=>v.id===l.id)?.items.length||0))}};
}
function validateContext(c){
 exact(c,['version','requestID','revision','utterance','now','timeZone','locale','selectedListID','inventory','lists','purchases','context','aliases','preferences','recentOperations','coverage']);
 if(c.version!==2||!checkString(c.requestID)||!Number.isSafeInteger(c.revision)||c.revision<0||!checkString(c.utterance,16000)||!Number.isFinite(Date.parse(c.now))||!checkString(c.locale,40)||!checkString(c.timeZone,100))throw Error('Invalid context envelope');
 new Intl.DateTimeFormat('en-US',{timeZone:c.timeZone});
 if(!Array.isArray(c.inventory)||c.inventory.length>20||!Array.isArray(c.lists)||c.lists.length>12||!Array.isArray(c.aliases)||c.aliases.length>20||!Array.isArray(c.recentOperations)||c.recentOperations.length>4||!c.preferences||Object.keys(c.preferences).length>10)throw Error('Context exceeds minimization limits');
 if(!Array.isArray(c.purchases)||c.purchases.length>12)throw Error('Purchase context exceeds minimization limit');
 const ids=new Set();
 function fields(x){for(const k of ['brand','size','unit','location','stock','quantityVerification','dateSource','status','purchasedBy'])if(k in x&&x[k]!==null&&!checkString(x[k]))throw Error('Invalid context field');if(x.quantity!==null&&(!Number.isFinite(x.quantity)||x.quantity<0))throw Error('Invalid context quantity');for(const k of ['confirmedAt','date'])if(k in x&&x[k]!==null&&(typeof x[k]!=='string'||!Number.isFinite(Date.parse(x[k]))))throw Error('Invalid context date');}

 for(const x of c.inventory){exact(x,['id','name','brand','size','quantity','unit','location','status','stock','quantityVerification','confirmedAt','recordRevision','date','dateSource']);if(!checkString(x.id)||ids.has(x.id)||!checkString(x.name)||x.recordRevision!==null&&(!Number.isSafeInteger(x.recordRevision)||x.recordRevision<0))throw Error('Invalid inventory context');fields(x);ids.add(x.id);}
 for(const l of c.lists){exact(l,['id','name','permission','items']);if(!checkString(l.id)||!checkString(l.name)||!['edit','read'].includes(l.permission)||!Array.isArray(l.items)||l.items.length>40)throw Error('Invalid list context');for(const x of l.items){exact(x,['id','name','brand','size','quantity','unit','status','purchasedBy']);if(!checkString(x.id)||ids.has(x.id)||!checkString(x.name))throw Error('Invalid row context');fields(x);ids.add(x.id);}}
 for(const x of c.purchases){exact(x,['id','name','brand','size','quantity','unit','location','status','listID','purchasedAt','recordedAt']);if(!checkString(x.id)||ids.has(x.id)||!checkString(x.name)||x.status!=='recorded'||!c.lists.some(l=>l.id===x.listID)||!Number.isFinite(Date.parse(x.recordedAt))||x.purchasedAt!==null&&!Number.isFinite(Date.parse(x.purchasedAt)))throw Error('Invalid purchase context');fields(x);ids.add(x.id);}
 exact(c.context,['lastID','lastDomain']);if(c.context.lastID!==null&&!ids.has(c.context.lastID))throw Error('Unknown context reference');
 exact(c.coverage,['inventoryTotal','inventoryIncluded','inventoryIncomplete','listDataIncomplete','purchaseDataIncomplete']);if(!Number.isSafeInteger(c.coverage.inventoryTotal)||c.coverage.inventoryTotal<c.inventory.length||c.coverage.inventoryIncluded!==c.inventory.length||typeof c.coverage.inventoryIncomplete!=='boolean'||typeof c.coverage.listDataIncomplete!=='boolean'||typeof c.coverage.purchaseDataIncomplete!=='boolean')throw Error('Invalid coverage');
 for(const a of c.aliases){exact(a,['name','targetID']);if(!checkString(a.name)||!ids.has(a.targetID))throw Error('Invalid alias');}
 for(const [name,p]of Object.entries(c.preferences)){if(!checkString(name)||!p||typeof p!=='object'||Array.isArray(p)||Object.keys(p).some(k=>!['name','brand','size','unit','location'].includes(k))||Object.values(p).some(v=>v!==null&&!checkString(v)))throw Error('Invalid preference');}
 for(const recent of c.recentOperations){exact(recent,['eventID','summary']);if(!checkString(recent.eventID)||recent.summary!==null&&(!Array.isArray(recent.summary)||recent.summary.length>8))throw Error('Invalid recent operations');for(const x of recent.summary||[]){exact(x,['kind','targetID','listID','name','quantity','unit']);if(!checkString(x.kind)||x.name!==null&&!checkString(x.name)||x.quantity!==null&&(!Number.isFinite(x.quantity)||x.quantity<0))throw Error('Invalid recent summary');}}
 // Only already minimized bounded data crosses the provider boundary. No hidden attachments or snapshots.
 if(JSON.stringify(c).length>100000)throw Error('Context too large');return c;
}
function validate(plan,context){
 validateContext(context);
 exact(plan,Object.keys(schema.properties));
 if(plan.version!==2||plan.requestID!==context.requestID||plan.revision!==context.revision||!['execute','clarify','confirm','noop'].includes(plan.decision)||!(plan.clarification===null||checkString(plan.clarification,1000))||!Array.isArray(plan.operations)||plan.operations.length>40)throw Error('Invalid plan envelope');
 if(['clarify','confirm'].includes(plan.decision)&&!checkString(plan.clarification,1000))throw Error('Actionable clarification required');
 if(plan.decision==='execute'&&!plan.operations.length)throw Error('Empty executable plan');
 if(plan.decision!=='execute'&&plan.operations.length)throw Error('Non-executable decision contains operations');
 const lists=new Map(context.lists.map(l=>[l.id,l]));const inventory=new Map(context.inventory.map(x=>[x.id,x]));const rows=new Map(context.lists.flatMap(l=>l.items.map(x=>[x.id,{...x,listID:l.id}])));const purchases=new Map(context.purchases.map(x=>[x.id,x]));const all=new Set([...inventory.keys(),...rows.keys(),...purchases.keys()]);
 for(const op of plan.operations){
  exact(op,Object.keys(operationSchema.properties));
  if(!checkString(op.evidenceText,1000)||!context.utterance.includes(op.evidenceText))throw Error('Ungrounded evidence quote');
  if(!kinds.includes(op.kind)||op.certainty!=='certain'||!operationSchema.properties.basis.enum.includes(op.basis)||typeof op.whole!=='boolean'||!Array.isArray(op.queryIDs)||op.queryIDs.length>60||op.queryIDs.some(id=>!all.has(id)))throw Error('Uncertain or unsupported operation');
  for(const f of ['listID','targetID','date','dateLabel','note'])if(op[f]!==null&&!checkString(op[f],f==='note'?1000:200))throw Error('Invalid field');
  if(op.listID!==null&&!lists.has(op.listID))throw Error('Unknown list');
  if(op.targetID!==null&&!all.has(op.targetID))throw Error('Unknown target ID');
  if(op.product!==null){exact(op.product,Object.keys(productSchema.properties));const p=op.product;if(!checkString(p.name)||p.quantity!==null&&(!Number.isFinite(p.quantity)||p.quantity<0)||['brand','size','unit','location'].some(k=>p[k]!==null&&!checkString(p[k])))throw Error('Invalid product/amount');}
  if(op.purchaseData!==null){const d=op.purchaseData;exact(d,Object.keys(purchaseSchema.properties));if(op.kind!=='PURCHASE'&&!(['UPDATE','REPLACE'].includes(op.kind)&&purchases.has(op.targetID)))throw Error('Purchase metadata target required');if(d.merchant!==null&&!checkString(d.merchant)||d.currency!==null&&!/^[A-Z]{3}$/.test(d.currency))throw Error('Invalid purchase metadata');for(const k of ['unitPriceMinor','totalMinor'])if(d[k]!==null&&(!Number.isSafeInteger(d[k])||d[k]<0||d[k]>1000000000000||d.currency===null))throw Error('Invalid recorded price');if(d.purchasedAt!==null){if(!Number.isFinite(Date.parse(d.purchasedAt)))throw Error('Invalid purchase date');if(/^\d{4}-\d{2}-\d{2}$/.test(d.purchasedAt)){const parts=new Intl.DateTimeFormat('en-CA',{timeZone:context.timeZone,year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date(context.now));const day=parts.find(x=>x.type==='year').value+'-'+parts.find(x=>x.type==='month').value+'-'+parts.find(x=>x.type==='day').value;if(new Date(d.purchasedAt+'T00:00:00Z').toISOString().slice(0,10)!==d.purchasedAt||d.purchasedAt>day)throw Error('Invalid purchase date');}else if(Date.parse(d.purchasedAt)>Date.parse(context.now))throw Error('Invalid purchase date');}}
  const listAction=['ADD','UPDATE','REPLACE','REMOVE','NOTE','CHECK_LIST','UNCHECK_LIST','PURCHASE'].includes(op.kind);
  if(listAction){const l=lists.get(op.listID??context.selectedListID);if(!l)throw Error('List selection required');if(context.selectedListID===null&&!context.utterance.toLowerCase().includes(l.name.toLowerCase())&&!l.items.some(x=>x.id===context.context.lastID))throw Error('Ambiguous list selection requires clarification');if(l.permission!=='edit')throw Error('List permission denied');if(op.targetID!==null&&((!rows.has(op.targetID)&&!purchases.has(op.targetID))||(rows.get(op.targetID)||purchases.get(op.targetID)).listID!==l.id||purchases.has(op.targetID)&&!['UPDATE','REPLACE','REMOVE','NOTE'].includes(op.kind)))throw Error('Wrong list reference');}
  if(['UPDATE','REPLACE','REMOVE','NOTE','CHECK_LIST','UNCHECK_LIST'].includes(op.kind)&&!rows.has(op.targetID)&&!purchases.has(op.targetID))throw Error('List or purchase target required');
  if(['CONSUME','DISCARD','OPEN','STOCK_LOW','STOCK_OUT','STOCK_UNCERTAIN','STOCK_MOVE','DATE_SET','DATE_CLEAR'].includes(op.kind)&&!inventory.has(op.targetID))throw Error('Inventory target required');
  if(op.kind==='STOCK_SET'&&op.targetID!==null&&!inventory.has(op.targetID))throw Error('Wrong stock reference');
  if(['ADD','PURCHASE','STOCK_SET','UPDATE','REPLACE','STOCK_MOVE'].includes(op.kind)&&!op.product)throw Error('Product required');
  if(['CHECK_LIST','UNCHECK_LIST'].includes(op.kind)&&(!rows.has(op.targetID)||!['explicit_plan','explicit_correction'].includes(op.basis)))throw Error('Explicit list check required');
  if(['UPDATE','REPLACE','REMOVE','NOTE'].includes(op.kind)&&op.basis!=='explicit_correction')throw Error('Explicit correction required');
  if(op.kind==='UPDATE'&&op.product&&(rows.has(op.targetID)||purchases.has(op.targetID))&&op.product.name!==(rows.get(op.targetID)||purchases.get(op.targetID)).name)throw Error('Identity changes require explicit replacement');
  if(['ADD','PURCHASE'].includes(op.kind)&&op.product?.quantity===0)throw Error('Positive purchase/list amount or unknown required');
  if(op.dateLabel!==null&&!['bestBefore','useBy','expiration'].includes(op.dateLabel))throw Error('Invalid date label');
  if(op.kind==='PURCHASE'&&op.basis!=='explicit_purchase')throw Error('Purchase evidence required');
  if(op.kind==='ADD'&&!['explicit_plan','explicit_correction'].includes(op.basis))throw Error('Plan evidence required');
  if(op.kind==='STOCK_SET'&&op.basis!=='explicit_stock')throw Error('Stock observation required');
  if(['CONSUME','DISCARD'].includes(op.kind)&&(op.basis!=='explicit_consumption'||(!op.whole&&!(op.product?.quantity>0))))throw Error('Consumption amount/evidence required');
  if(op.kind==='DATE_SET'&&(!/^\d{4}-\d{2}-\d{2}$/.test(op.date||'')||new Date(op.date+'T00:00:00Z').toISOString().slice(0,10)!==op.date||!['bestBefore','useBy','expiration'].includes(op.dateLabel)||op.basis!=='explicit_date'))throw Error('Explicit civil date required');
  if(op.kind==='STOCK_MOVE'&&!checkString(op.product.location))throw Error('Location required');
  if(op.kind==='OPEN'&&op.basis!=='explicit_opening')throw Error('Explicit opening observation required');
  if(op.kind==='DATE_CLEAR'&&!['explicit_date','explicit_correction'].includes(op.basis))throw Error('Explicit date correction required');
  if(['STOCK_LOW','STOCK_OUT','STOCK_UNCERTAIN','STOCK_MOVE'].includes(op.kind)&&!['explicit_stock','explicit_consumption'].includes(op.basis))throw Error('Explicit stock observation required');
  if(op.kind==='QUERY'&&op.basis!=='query'||op.kind==='SUGGEST'&&op.basis!=='suggestion')throw Error('Invalid read-only intent basis');
  if(op.kind==='NOTE'&&!checkString(op.note,1000))throw Error('Note required');
 }
 if(plan.operations.filter(o=>o.kind==='REMOVE').length>1)throw Error('Batch removal requires explicit user confirmation');
 const purchaseKeys=new Set(),purchaseTargets=new Set();for(const o of plan.operations.filter(o=>o.kind==='PURCHASE')){const k=JSON.stringify([o.listID??context.selectedListID,...[o.product?.name,o.product?.brand,o.product?.size,o.product?.unit].map(x=>typeof x==='string'?x.normalize('NFKC').trim().toLowerCase():null)]);if(o.targetID!==null&&purchaseTargets.has(o.targetID))throw Error('Duplicate purchase target');if(o.targetID!==null)purchaseTargets.add(o.targetID);if(purchaseKeys.has(k))throw Error('Duplicate purchase intent; clarify instead of duplicate stock');purchaseKeys.add(k);}
 if(plan.operations.some(o=>o.kind==='UNDO')&&plan.operations.length!==1)throw Error('Undo must be separate');
 return plan;
}
function apply(core,state,plan,context,eventID,now){
 if(state.receipts.includes(eventID))return {state:clone(state),commands:[],status:'replayed',message:'Already applied; no duplicate purchase.'};
 validate(plan,context);
 if(state.revision!==context.revision)throw Error('Stale context; retry with current state');
 if(state.inventory.length!==context.coverage.inventoryTotal)throw Error('Inventory changed while planning');
 for(const observed of context.inventory){const current=state.inventory.find(x=>x.id===observed.id);if(!current)throw Error('Target removed while planning');for(const [k,v]of Object.entries(observed)){const value=current[k]??(['stock','quantityVerification'].includes(k)?'unknown':k==='status'?'active':null);if(value!==v)throw Error('Target changed while planning');}}
 for(const observedList of context.lists){const currentList=state.lists.find(l=>l.id===observedList.id);if(!currentList||currentList.permission!==observedList.permission)throw Error('List permissions changed while planning');for(const observed of observedList.items){const current=currentList.items.find(x=>x.id===observed.id);if(!current||Object.entries(observed).some(([k,v])=>(current[k]??null)!==v))throw Error('List target changed while planning');}}

 for(const observed of context.purchases){const current=(state.purchases||[]).find(x=>x.id===observed.id);if(!current||Object.entries(observed).some(([k,v])=>(current[k]??null)!==v))throw Error('Purchase changed while planning');}
 if(plan.decision!=='execute')return {state:clone(state),commands:[{kind:plan.decision==='noop'?'NOOP':plan.decision==='confirm'?'CONFIRM':'CLARIFY'}],status:plan.decision,message:plan.decision==='noop'?'No household changes made.':'Nothing changed. '+(plan.clarification||'Please clarify the operation.')};
 const commands=plan.operations.map(op=>({kind:op.kind,listID:['QUERY','SUGGEST'].includes(op.kind)?null:op.listID??context.selectedListID,targetID:op.targetID,product:op.product,whole:op.whole,quantity:op.product?.quantity??null,unit:op.product?.unit??null,name:op.product?.name??null,note:op.note,dateText:op.date,label:op.dateLabel,queryIDs:op.queryIDs,structured:true,timeZone:context.timeZone,...(op.kind==='PURCHASE'?{sourceKind:'voice'}:{}),...(op.purchaseData?Object.fromEntries(Object.entries(op.purchaseData).filter(([,v])=>op.kind==='PURCHASE'||v!==null)):{} )}));
 return core.execute(state,commands,eventID,now);
}
function handlePlan(state,plan,context,eventID,now){return apply(root.HouseholdVoice,state,plan,context,eventID,now);}
const api={schema,buildContext,validateContext,validate,apply,handlePlan};root.VoicePlanV2=api;if(typeof module!=='undefined')module.exports=api;
})(typeof globalThis!=='undefined'?globalThis:this);
