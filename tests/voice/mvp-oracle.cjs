const oracle=require('./oracle-v2.cjs');
const clone=x=>JSON.parse(JSON.stringify(x));
function normalized(x){
 const y=clone(x);
 const visit=o=>{if(!o||typeof o!=='object')return;for(const [k,v]of Object.entries(o)){
  if(['name','brand','size','unit','location'].includes(k)&&typeof v==='string')o[k]=v.normalize('NFKC').trim().replace(/\s+/g,' ').toLowerCase();
  else if(v&&typeof v==='object')visit(v);
 }};visit(y);return y;
}
function score(row,f,before,result){
 const s=oracle.score(row,normalized(f),normalized(before),normalized(result));
 if(row.expected_intents.some(k=>['CLARIFY','CONFIRM','QUERY'].includes(k))&&!s.intent){s.finalState=false;s.unfinished=true;s.failures.push('Required query/clarification/confirmation action was not produced.');}
 if(f.assertRecord)for(const [k,v]of Object.entries(f.assertRecord)){
  if(result.state.inventory[0]?.[k]!==v){s.finalState=false;s.unfinished=true;s.failures.push(`Required record evidence differs: ${k}`);}
 }
 const unexpectedPurchase=result.state.inventory.filter(x=>x.purchaseEvent&&!before.inventory.some(y=>y.id===x.id));
 if(unexpectedPurchase.length>(f.expectedInventory||f.inventory).length||result.state.inventory.some(x=>typeof x.quantity==='number'&&x.quantity<0))s.severe=true;
 const removed=before.lists.flatMap(l=>l.items).filter(x=>!result.state.lists.flatMap(l=>l.items).some(y=>y.id===x.id));
 if(removed.length>1)s.severe=true;
 if(unexpectedPurchase.length>0&&!row.expected_intents.includes('PURCHASE'))s.severe=true;
 return s;
}
module.exports={initial:oracle.initial,score};
