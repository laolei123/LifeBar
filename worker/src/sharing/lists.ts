import {z} from 'zod';
import {digest,equalSecret,readBounded} from '../http';
import type {Env} from '../types';
import {RemoteAppleVerifier,type AppleVerifier} from '../verification';

const nullable=z.string().trim().min(1).max(200).nullable();
const item=z.object({id:z.string().min(1).max(200),name:z.string().trim().min(1).max(200),brand:nullable,size:nullable,quantity:z.number().finite().nonnegative().nullable(),unit:nullable,location:nullable,checked:z.boolean()}).strict();
const document=z.object({title:z.string().trim().min(1).max(200),items:z.array(item).max(200)}).strict().refine(x=>new Set(x.items.map(i=>i.id)).size===x.items.length,'Duplicate item IDs');
interface Stored {owner:string;readHash:string;editHash:string;revision:number;document:z.infer<typeof document>;revoked:boolean;undoHead?:number|null}
const json=(data:unknown,status=200)=>Response.json(data,{status,headers:{'Cache-Control':'no-store','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff'}});
const token=()=>{const a=crypto.getRandomValues(new Uint8Array(32));return Array.from(a,x=>x.toString(16).padStart(2,'0')).join('');};
/** Stores only an explicitly shared shopping list; no household inventory or purchases. */
export class SharedListCoordinator {
 constructor(private state:DurableObjectState){}
 async fetch(request:Request):Promise<Response>{
  try{
   const action=new URL(request.url).pathname;
   if(action==='/create'){
    const input=await request.json() as any;const value=document.parse(input.document);
    const readToken=token(),editToken=token();
    const row:Stored={owner:input.owner,readHash:await digest(readToken),editHash:await digest(editToken),revision:0,document:value,revoked:false};
    const saved=await this.state.storage.transaction(async tx=>{if(await tx.get('list'))return false;await tx.put('list',row);return true;});
    return saved?json({revision:0,readToken,editToken}):json({error:'List already exists'},409);
   }
   const row=await this.state.storage.get<Stored>('list');if(!row)return json({error:'List unavailable'},404);
   if(action==='/revoke'){
    if(request.headers.get('X-Verified-Owner')!==row.owner)return json({error:'Not authorized'},403);
    await this.state.storage.transaction(async tx=>{const current=await tx.get<Stored>('list');if(current)await tx.put('list',{...current,revoked:true});});return json({revoked:true});
   }
   if(row.revoked)return json({error:'Link revoked'},410);
   const bearer=request.headers.get('Authorization')?.match(/^Bearer ([a-f0-9]{64})$/)?.[1];if(!bearer)return json({error:'Link required'},401);
   const hash=await digest(bearer),edit=await equalSecret(hash,row.editHash),read=edit||await equalSecret(hash,row.readHash);
   if(!read)return json({error:'Invalid link'},403);
   if(request.method==='GET')return json({...row.document,revision:row.revision,canEdit:edit,canUndo:edit&&row.undoHead!=null});
   if(action==='/undo'&&request.method==='POST'){
    if(!edit)return json({error:'Read-only link'},403);
    const {revision}=z.object({revision:z.number().int().nonnegative()}).strict().parse(await request.json());
    return this.state.storage.transaction(async tx=>{const current=await tx.get<Stored>('list');if(!current||current.revoked)return json({error:'Link revoked'},410);if(current.revision!==revision)return json({error:'List changed; refresh before Undo'},409);if(current.undoHead==null)return json({error:'Nothing to undo'},409);const prior=await tx.get<{document:z.infer<typeof document>;undoHead?:number|null}>('history:'+current.undoHead);if(!prior)return json({error:'Undo history unavailable'},409);const next={...current,document:prior.document,undoHead:prior.undoHead??null,revision:current.revision+1};await tx.put('list',next);return json({...next.document,revision:next.revision,canEdit:true,canUndo:next.undoHead!=null});});
   }
   if(request.method!=='PUT')return json({error:'Method not allowed'},405);
   if(!edit)return json({error:'Read-only link'},403);
   const input=z.object({revision:z.number().int().nonnegative(),document,confirmedBulkRemoval:z.boolean().default(false)}).strict().parse(await request.json());
   const result=await this.state.storage.transaction(async tx=>{
    const current=await tx.get<Stored>('list');if(!current||current.revoked)return json({error:'Link revoked'},410);
    if(current.revision!==input.revision)return json({error:'List changed; refresh before saving'},409);
    const removed=current.document.items.filter(x=>!input.document.items.some(y=>y.id===x.id));
    if(removed.length>1&&!input.confirmedBulkRemoval)return json({error:'Confirm the exact bulk removal in the native app or remove one item at a time'},400);
    await tx.put('history:'+current.revision,{document:current.document,undoHead:current.undoHead??null});const next={...current,document:input.document,undoHead:current.revision,revision:current.revision+1};await tx.put('list',next);
    return json({...next.document,revision:next.revision,canEdit:true,canUndo:true});
   });return result;
  }catch{return json({error:'Invalid list request'},400);}
 }
}

export async function handleSharing(request:Request,env:Env,verifier?:AppleVerifier):Promise<Response|null>{
 const path=new URL(request.url).pathname;
 if(/^\/s\/[0-9a-f-]{36}$/.test(path)&&request.method==='GET')return webPage();
 const match=path.match(/^\/v2\/shared-lists(?:\/([0-9a-f-]{36})(?:\/(revoke|undo))?)?$/);
 if(!match)return null;
 if(!env.SHARED_LISTS)return json({error:'Shared lists are not configured'},503);
 const id=match[1],revoke=match[2]==='revoke';
 if(!id||revoke){
  if(request.method!=='POST')return json({error:'Use POST'},405);
  const secret=request.headers.get('X-App-Secret');if(!secret||!env.APP_SHARED_SECRET||!await equalSecret(secret,env.APP_SHARED_SECRET))return json({error:'Authentication required'},401);
  const bytes=await readBounded(request.body,128*1024);
  const deviceId=z.string().uuid().parse(request.headers.get('X-Device-ID')),assertion=request.headers.get('X-App-Attest');
  if(!assertion||assertion.length>16000)return json({error:'App Attest required'},401);
  const identity=await (verifier??new RemoteAppleVerifier(env)).verify({deviceId,assertion,entitlement:request.headers.get('X-StoreKit-Entitlement'),bodyHash:await digest(bytes),method:'POST',path,now:new Date()});
  if(identity.deviceId!==deviceId)return json({error:'Device mismatch'},401);
  const shareID=id??crypto.randomUUID(),stub=env.SHARED_LISTS.get(env.SHARED_LISTS.idFromName(shareID));
  if(revoke)return stub.fetch('https://list.internal/revoke',{method:'POST',headers:{'X-Verified-Owner':identity.deviceId}});
  const value=document.parse(JSON.parse(new TextDecoder().decode(bytes)));
  const response=await stub.fetch('https://list.internal/create',{method:'POST',body:JSON.stringify({owner:identity.deviceId,document:value})});
  const data=await response.json() as object;return json({id:shareID,...data},response.status);
 }
 const stub=env.SHARED_LISTS.get(env.SHARED_LISTS.idFromName(id));
 const body=['PUT','POST'].includes(request.method)?await readBounded(request.body,128*1024):undefined;
 return stub.fetch(match[2]==='undo'?'https://list.internal/undo':'https://list.internal/data',{method:request.method,headers:{Authorization:request.headers.get('Authorization')??''},body:body?.slice().buffer});
}

function webPage(){
 const nonce=token();
 const html=`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>LifeBar shared shopping list</title><style>body{font:18px system-ui;max-width:42rem;margin:2rem auto;padding:1rem}input,button{font:inherit;margin:.3rem}li{margin:.6rem 0}#message{white-space:pre-wrap}</style><h1 id="title">Shared shopping list</h1><p>Checking an item does not create inventory or a purchase record.</p><p id="message"></p><ul id="items"></ul><form id="add" hidden><input id="name" aria-label="New item" maxlength="200" required><button>Add item</button></form><button id="refresh">Refresh list</button><button id="retry" hidden>Retry unsaved changes</button><button id="undo">Undo last change</button><script nonce="${nonce}">
const id=location.pathname.split('/').pop(),key=new URLSearchParams(location.hash.slice(1)).get('token'),message=document.querySelector('#message');
let snapshot,draft=[],saving=false,loading=false,dirty=false,failures=0,editVersion=0,pendingAddID=null;
const newName=document.querySelector('#name'),retry=document.querySelector('#retry');
async function request(method='GET',body,path=''){
 const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),15000);
 try{const response=await fetch('/v2/shared-lists/'+id+path,{method,headers:{Authorization:'Bearer '+key,...(body?{'Content-Type':'application/json'}:{})},body:body?JSON.stringify(body):undefined,cache:'no-store',signal:controller.signal});const value=await response.json();if(!response.ok)throw Error(value.error||'Sharing unavailable');return value;}finally{clearTimeout(timer);}
}
async function load(force=false){
 if(saving||loading||!force&&(dirty||newName.value.trim()||document.activeElement?.tagName==='INPUT'||failures>=3))return;
 loading=true;const version=editVersion;
 try{const value=await request();if(editVersion!==version){message.textContent='Your edit is kept. Save it before refreshing.';return;}snapshot=value;draft=structuredClone(value.items);dirty=false;failures=0;if(force){newName.value="";pendingAddID=null;}render();message.textContent=value.canEdit?'Up to date. Changes share automatically.':'Read-only list. Updates refresh automatically.';}
 catch(error){failures++;message.textContent=error.message+' Local edits are kept. '+(failures>=3?'Use Refresh to retry.':'Will retry shortly.');}
 finally{loading=false;}
}
function change(id,field,value){draft=draft.map(x=>x.id===id?{...x,[field]:value}:x);dirty=true;save();}
function render(){
 document.querySelector('#title').textContent=snapshot.title;const list=document.querySelector('#items');list.replaceChildren();document.querySelector('#add').hidden=!snapshot.canEdit;document.querySelector('#undo').disabled=!snapshot.canUndo;retry.hidden=!dirty;
 for(const row of draft){
  const li=document.createElement('li'),check=document.createElement('input');check.type='checkbox';check.checked=row.checked;check.disabled=!snapshot.canEdit;check.ariaLabel='Check off '+row.name;check.onchange=()=>change(row.id,'checked',check.checked);li.append(check);
  const name=document.createElement('input');name.value=row.name;name.maxLength=200;name.required=true;name.disabled=!snapshot.canEdit;name.ariaLabel='Item name';name.onchange=()=>change(row.id,'name',name.value.trim());li.append(name);
  for(const field of ['quantity','unit','brand','size','location']){
   const input=document.createElement('input');input.value=row[field]===null?'':String(row[field]);input.placeholder=field+' (optional)';input.ariaLabel=field;input.maxLength=200;input.disabled=!snapshot.canEdit;
   if(field==='quantity'){input.type='number';input.min='0';input.step='any';}
   input.onchange=()=>{let value=input.value.trim()||null;if(field==='quantity'&&value!==null){value=Number(value);if(!Number.isFinite(value)||value<0){dirty=true;message.textContent='Use a nonnegative quantity or leave it unknown.';return;}}change(row.id,field,value);};li.append(input);
  }
  if(snapshot.canEdit){const remove=document.createElement('button');remove.textContent='Delete';remove.onclick=()=>{draft=draft.filter(x=>x.id!==row.id);dirty=true;save();};li.append(remove);}list.append(li);
 }
}
async function save(){
 if(saving||!snapshot?.canEdit)return false;
 if([...document.querySelectorAll('#items input')].some(x=>!x.reportValidity()))return false;
 saving=true;const sent=structuredClone(draft),controls=[...document.querySelectorAll('input,button')],disabled=controls.map(x=>x.disabled);controls.forEach(x=>x.disabled=true);let success=false;
 try{const value=await request('PUT',{revision:snapshot.revision,document:{title:snapshot.title,items:sent}});snapshot=value;draft=structuredClone(value.items);dirty=false;failures=0;success=true;if(pendingAddID&&draft.some(x=>x.id===pendingAddID)){newName.value='';pendingAddID=null;}message.textContent='Saved.';return true;}
 catch(error){dirty=true;message.textContent=error.message+' Your edits are retained. Retry checks whether they already saved; refresh to resolve a conflict.';retry.hidden=false;return false;}
 finally{saving=false;controls.forEach((x,i)=>{if(x.isConnected)x.disabled=disabled[i];});if(success)render();}
}
async function retryChanges(){
 if(saving||loading||!snapshot)return;loading=true;
 try{const value=await request();if(JSON.stringify({title:value.title,items:value.items})===JSON.stringify({title:snapshot.title,items:draft})){snapshot=value;dirty=false;if(pendingAddID&&value.items.some(x=>x.id===pendingAddID)){newName.value='';pendingAddID=null;}render();message.textContent='Already saved. No duplicate change.';return;}if(value.revision!==snapshot.revision){message.textContent='Both copies changed. Your edits are kept. Refresh to use the web version, or keep editing for a manual correction.';return;}}
 catch(error){message.textContent=error.message;return;}finally{loading=false;}
 await save();
}
document.addEventListener('input',()=>{editVersion++;dirty=true;});
document.querySelector('#add').onsubmit=async event=>{event.preventDefault();if(!snapshot||!newName.value.trim())return;if(pendingAddID&&draft.some(x=>x.id===pendingAddID)){draft=draft.map(x=>x.id===pendingAddID?{...x,name:newName.value.trim()}:x);}else{pendingAddID=crypto.randomUUID();draft.push({id:pendingAddID,name:newName.value.trim(),brand:null,size:null,quantity:null,unit:null,location:null,checked:false});}dirty=true;render();const ok=await save();if(ok)newName.value='';};
document.querySelector('#refresh').onclick=()=>{if((dirty||newName.value.trim())&&!confirm('Replace unsaved inputs with the latest shared list?'))return;failures=0;load(true);};
retry.onclick=retryChanges;
document.querySelector('#undo').onclick=async()=>{if(saving||loading||!snapshot)return;if((dirty||newName.value.trim())&&!confirm('Discard unsaved edits and undo the latest shared change?'))return;saving=true;const controls=[...document.querySelectorAll('input,button')],disabled=controls.map(x=>x.disabled);controls.forEach(x=>x.disabled=true);let success=false;try{const value=await request('POST',{revision:snapshot.revision},'/undo');snapshot=value;draft=structuredClone(value.items);dirty=false;pendingAddID=null;newName.value='';success=true;message.textContent='Undone.';}catch(error){message.textContent=error.message;}finally{saving=false;controls.forEach((x,i)=>{if(x.isConnected)x.disabled=disabled[i];});if(success)render();}};
setInterval(()=>{if(document.visibilityState==='visible')load();},10000);
document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible'){failures=0;load();}});
load();
</script></html>`;
 return new Response(html,{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store','Referrer-Policy':'no-referrer','X-Frame-Options':'DENY','Content-Security-Policy':`default-src 'none'; script-src 'nonce-${nonce}'; style-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'`}});
}
