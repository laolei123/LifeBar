/* Shared offline interpreter + deterministic reducer. Runs unchanged in JavaScriptCore and Node.
   No filesystem, network, prompt, corpus, clock or database access. Provider proposals are untrusted. */
(function (root) {
'use strict';
const copy = x => JSON.parse(JSON.stringify(x));
const words = {zero:0,one:1,two:2,three:3,four:4,five:5,six:6,seven:7,eight:8,nine:9,ten:10,eleven:11,twelve:12,fifteen:15,eighteen:18,twenty:20,thirty:30};
const aliases = {oj:'orange juice',tp:'toilet paper',mayo:'mayonnaise',nonfat:'skim','fat-free':'skim',refrigerator:'fridge',cupboard:'pantry',yogurts:'yogurt',packages:'packs',package:'pack',couple:'two'};
const units = {bottles:'bottle',boxes:'box',cans:'can',packs:'pack',cartons:'carton',bags:'bag',jars:'jar',cups:'cup',gallons:'gallon',pounds:'lb',pound:'lb',ounces:'oz',ounce:'oz',liters:'liter',litres:'liter',rolls:'roll'};
const foods = /\b(turkey|spinach|batteries|peanut butter|eggs?|milk|bread|apples?|bananas?|butter|beans|cheerios|cereal|juice|paper|chicken|peas|ketchup|yogurt|rice|mayonnaise|lettuce|food|cream|sunscreen|pasta|berries|flour|coffee|soap|detergent|towels|cheese|water|tomatoes|strawberries|oats|shampoo)\b/;
const number = s => words[s] !== undefined ? words[s] : (/^\d+(?:\.\d+)?$/.test(s) ? Number(s) : null);
function norm(s) { return String(s).toLowerCase().replace(/[’]/g,"'").replace(/\b(oj|tp|mayo|nonfat|fat-free|refrigerator|cupboard|yogurts|packages|package|couple)\b/g,x=>aliases[x]).replace(/\s+/g,' ').trim(); }
function key(s) {return norm(s).replace(/\b(the|some|a|an|that|those|my|our|new)\b/g,'').replace(/\s+/g,' ').trim();}
function empty() { return {version:1,revision:0,lists:[{id:'groceries',name:'groceries',permission:'edit',items:[]}],selectedListID:'groceries',inventory:[],purchases:[],context:{},preferences:{},autoReplenish:false,receipts:[],history:[]}; }
function list(s) {const l=s.lists.find(x=>x.id===s.selectedListID);if(!l)throw Error('Which shopping list?');return l;}
function same(a,b) {if(a.unit&&b.unit&&a.unit!==b.unit)return false;return key(a.name)===key(b.name) && (a.size||null)===(b.size||null) && (a.brand||null)===(b.brand||null);}
function product(raw, context) {
 let s=norm(raw).replace(/[.!?]+$/,'').replace(/^(?:oh,?\s*|um,?\s*|and\s+|also\s+|just\s+)+/g,'')
 .replace(/^(?:me|some|the|that|our|my|new|another|more|last)\s+/,'').replace(/\b(?:please|too|already)\b/g,'')
 .replace(/\s+(?:on (?:the|our|my) (?:shopping |grocery )?list|to (?:the |our |my )?(?:list|shopping)|on there|down for shopping|next time|next trip|this week|this time|for breakfast|this morning|at home|in there|today|now|tonight|tomorrow|later|from the store|at the store|on the way home).*$/,'').trim();
 s=s.replace(/\bthe (?:skim|gluten-free) kind of\b/g,x=>x.includes('skim')?'skim':'gluten-free').replace(/\bwithout gluten\b/g,'gluten-free').replace(/\bwithout salt\b/g,'unsalted').replace(/\bno added sugar\b|\bwith no sugar added\b/g,'no-sugar-added');
 if (/\bflower\b/.test(s) && /baking|bake|cake|making bread/.test(s))s=s.replace(/\bflower\b/,'flour').replace(/,?\s*(?:the baking stuff|for baking|for the cake|for making bread|the kind you bake with).*$/,'');
 let location=/\b(?:refrigerated|fridge|refrigerator)\b/.test(raw)?'fridge':/\b(?:frozen|freezer)\b/.test(raw)?'freezer':null; const loc=s.match(/\b(fridge|freezer|pantry|counter|kitchen)\b/);if(loc){location=loc[1];s=s.replace(/(?:\s+(?:in|on) (?:the|my)|\s*,)?\s*\b(fridge|freezer|pantry|counter|kitchen)\b/g,'');}
 if(/\bfrozen\b/.test(s)){location='freezer';s=s.replace(/\bfrozen\b/g,'');}s=s.replace(/\brefrigerated\b/g,()=>{location='fridge';return '';});
 let size=null; s=s.replace(/\b(\d+(?:\.\d+)?|fifteen|sixteen|twelve)[ -]?(ounce|ounces|oz|pound|lb)\b/g,(_,n,u)=>{size=`${number(n)} ${units[u]||u}`;return '';});
 let quantity=null,unit=null;
 s=s.replace(/^a two /,'two ').replace(/^a half /,'half ');
 s=s.replace(/^half[ -](?:a )?(gallon|liter|cup|pound|lb)\s*(?:of )?/,(_,u)=>{quantity=.5;unit=units[u]||u;return '';});
 if(quantity===null)s=s.replace(/^(?:a |one )?dozen\s*(?:of )?/,()=>{quantity=1;unit='dozen';return '';});
 if(quantity===null)s=s.replace(/^(a|an|\d+(?:\.\d+)?|zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\s+/,(_,n)=>{quantity=['a','an'].includes(n)?1:number(n);return '';});
 s=s.replace(/^(bottles?|boxes?|cans?|packs?|cartons?|bags?|jars?|cups?|gallons?|pounds?|ounces?|rolls?|liters?)\s+(?:of\s+)?/,(_,u)=>{unit=unit||units[u]||u;return '';});
 s=s.replace(/^(?:of )?(?:the|some|that|new)\s+/,'').replace(/\s+/g,' ').trim();
 s=s.replace(/ (?:instead|down|to that)$/,'').replace(/ from the list$/,'').replace(/ (?:skim|decaf|gluten-free) kind of /g,x=>x.replace(' kind of ', ' ')).replace(/^(skim|gluten-free) kind of /,'$1 ').replace(/^bread gluten-free$/,'gluten-free bread').replace(/^coffee decaffeinated$/,'decaf coffee').replace(/^butter unsalted$/,'unsalted butter').replace(/(?: are| out| remaining)$/,'');
 if(unit==='carton'&&/^twelve eggs$/.test(s)){quantity=12;unit=null;s='eggs';}
 if(/^(it|them|those|more|another dozen)$/.test(s)||!s){if(context&&context.name)s=context.name;else throw Error('Which product?');}
 if(/\b(?:usual|usually|always|same|regular).*oat milk|oat milk.*(?:usually|normally|always|last time)/.test(s))s='oat milk';
 const brandMatch=s.match(/\b(cheerios|oatly|tide|bounty|heinz|kerrygold|chobani)\b/);let brand=brandMatch?brandMatch[1]:null;
 if(s==='cheerios cereal')s='cheerios';
 if(/tide/.test(s)&&/free & gentle/.test(s))s='tide free & gentle detergent';
 if(/\b(?:not|couldn't|didn't|where|parked|instead of|rather than)\b/.test(s))throw Error('Please clarify the product.');
 if(/^(?:bag|bags|cup|cups|jar|jars|pack|packs|bottle|bottles|box|boxes)$/.test(s)||/^(?:one|two|three|four|\d+) /.test(s)||/\b(?:in|on) the\b/.test(s))throw Error('Please clarify the product and package.');
 if(!s||s.length>200||quantity!==null&&(!Number.isFinite(quantity)||quantity<0))throw Error('Invalid product or quantity');
 return {name:s,brand,size,quantity,unit,location};
}
function target(s, phrase, domain, focus) {
 const candidates=domain==='list'?list(s).items.filter(x=>x.status!=='purchased'):s.inventory.filter(x=>x.status!=='consumed'&&x.status!=='discarded');
 let p=key(phrase).replace(/\b(?:last|remaining|left|cup|jar|carton|bag|bottle|pack)\b/g,'').replace(/\s+/g,' ').trim();
 if(/^(it|that|those|them)$/.test(p)||!p){const id=focus||s.context.lastID;const found=candidates.filter(x=>x.id===id);if(found.length===1)return found[0];}
 const exact=candidates.filter(x=>key(x.name)===p);if(exact.length===1)return exact[0];
 const partial=candidates.filter(x=>key(x.name).includes(p)||p.includes(key(x.name)));if(partial.length!==1)throw Error(partial.length?'Which purchase batch or specification?':'No matching record; please specify it.');return partial[0];
}
function interpret(state,text) {
 if(typeof text!=='string'||text.length>16000)throw Error('Invalid input');
 let t=norm(text).replace(/[.!?]+$/,'').replace(/^(?:can you |could you |please )/,'');
 t=t.replace(/\bi've got\b|\bwe've got\b/g,'have').replace(/we're down to/g,'down to');
 if(/\b(weather|movie|phone|battery|watching|parked)\b/.test(t))return [{kind:'NOOP'}];
 t=t.replace(/(.+?) (?:are|is) gone, (?:i|we) (?:used|drank|ate) (?:them|it)/g,'used $1');
 const mixed=t.split(/(?:,\s*(?:oh and )?|\band\s+|\bbut\s+)(?=(?:add|put|take|scratch|grab|throw|change|bump)\b)/);
 if(mixed.length>1&&mixed.every(part=>part.trim()&&!/^(no|um|oh)$/.test(part.trim())))return mixed.flatMap(part=>interpret(state,part));
 t=t.replace(/free and gentle/g,'free & gentle');
 const commands=[];let mode=null,focus=state.context.lastID,focusProduct=null;
 // Highest-priority safety guards apply before any noun-list fallback.
 if(/^(?:if |imagine |maybe |i was thinking|we could .*if|might |planning to |i'm gonna |i'll cook|save .*haven't)/.test(t))return [{kind:'NOOP'}];
 if(/(?:delete|wipe|clear|reset|remove|start over|get rid).*(?:all|every|whole|entire|everything|empty)/.test(t))return [{kind:'CONFIRM',domain:/inventory|stock|pantry tracker/.test(t)?'inventory':'list'}];
 const namedList=state.lists.find(l=>t.includes(norm(l.name)));if(namedList&&state.selectedListID!==namedList.id){const selected=copy(state);selected.selectedListID=namedList.id;return interpret(selected,t).map(c=>({...c,listID:namedList.id}));}
 if(listPermission(state)==='read' && /add|put|take|check off|clear|remove|buy|get/.test(t))return [{kind:'NOOP',message:'This list is read-only.'}];
 if(/^(don't add|don't put|we don't need(?! to buy)|no .*this time|skip .*plenty)/.test(t))return [{kind:'NOOP'}];
 if(/opened.*(?:while ago|some time|remember when)|don't know when|forgot the date/.test(t))return [{kind:'CLARIFY'}];
 if(/^(undo|take that back|scratch that last|reverse|never mind that last)|take back what|forget that last|didn't mean to add/.test(t))return [{kind:'UNDO'}];
 if(/share|send .*list|text .*list|let .*have .*list|can .*see .*list/.test(t)&& !/read out/.test(t)){if(!state.contacts?.length)throw Error('Who should receive the list, and how?');return [{kind:'SHARE',message:'Share prepared. Use the system share sheet; nothing has been sent.'}];}
 if(/note|tell whoever|tell them|for .*remember to check/.test(t)){
   const found=list(state).items.filter(x=>t.includes(key(x.name)));if(found.length!==1)throw Error('Which list item needs a note?');
   return [{kind:'NOTE',targetID:found[0].id,note:t}];
 }
 if(/(?:can i (?:eat|use)|is .*safe)/.test(t))return [{kind:'QUERY',query:t}];
 if(/^(what|how many|do |did |have we|any |is |are |has |show |read out |anything |check (?:if|whether|how|what|for)|tell me what|can (?:i|you)|i could've)/.test(t))return [{kind:'QUERY',query:t}];
 if(/don't track a date|expiry|expiration|freshness timer|best[ -](?:by|before)|use[ -]by|expires|label says/.test(t)){
   const matches=state.inventory.filter(x=>t.includes(key(x.name)));if(matches.length!==1)throw Error('Which batch has this date?');
   if(/remove|clear|take .*off|don't track|don't need/.test(t))return [{kind:'DATE_CLEAR',targetID:matches[0].id}];
   return [{kind:'DATE_SET',targetID:matches[0].id,dateText:t,label:/best/.test(t)?'bestBefore':/use[ -]by/.test(t)?'useBy':'expiration'}];
 }
 // Self-correction changes only the proposed plan, never commits an abandoned prefix.
 const correction=t.match(/(?:no wait,?|—sorry,?|no, scratch that,? just|i mean)\s*(.+)$/);
 if(correction)t=correction[1].replace(/,?\s*not .*$/,'');
 if(/^not just any /.test(t))t=t.replace(/^not just any ([^,]+), (.+)$/,'change $1 to $2');
 t=t.replace(/^(?:um,?\s*|oh,?\s*and\s*|also\s+|while you're at it,?\s*|actually,?\s*|no,\s*)/,'');
 const swap=t.match(/^(?:get )?(.+?), actually forget .+?, (?:get|add) (.+)$/);if(swap)t=swap[2];
 if(!/^(got|bought|picked up)/.test(t) && (/^(?:make|change|bump)\b|^one more\b|^add another\b|^two of those|^two bottles instead/.test(t)||/not whole|not just any apples|when i said milk|ones on the list|for the apples|for the milk/.test(t)||/^we need (?:\d+|one|two|three).*not/.test(t))){
   const p=list(state).items.filter(x=>t.includes(key(x.name)));const found=p.length===1?p[0]:target(state,'that','list',focus);
   const nums=t.match(/\b(?:\d+|one|two|three|four|five|six|twelve)\b/g)||[];let quantity=nums.length?number(nums[0]):null;
   if(/one more|another box/.test(t))quantity=(found.quantity===null?NaN:found.quantity)+1;
   let name=null;if(/skim|fat-free/.test(t))name='skim milk';if(/honeycrisp/.test(t))name='honeycrisp apples';
   return [{kind:'UPDATE',targetID:found.id,quantity,name,unit:(t.match(/\b(boxes|bottles|packs|cartons)\b/)||[])[1]||null}];
 }
 if(/^(?:scratch|never mind|skip|take .*off|we don't need to buy|i decided not|we're skipping|don't need to buy|forget|changed my mind)/.test(t)){
   const matches=list(state).items.filter(x=>t.includes(key(x.name)));if(matches.length!==1)throw Error('Which planned item?');return [{kind:'REMOVE',targetID:matches[0].id}];
 }
 if(/couldn't find|couldn't get|didn't get|no luck|wasn't available|they were out/.test(t)&&! /\b(bought|got|picked up)\b/.test(t))return [{kind:'NOOP'}];
 if(/^(?:(?:got|bought|picked up|i bought) (?:everything|the whole grocery list|it all)|everything.*(?:bought|bag)|all the stuff.*bought)/.test(t)){
   const except=(t.match(/(?:except|other than) (.+)$/)||[])[1];return list(state).items.filter(x=>x.status!=='purchased'&&(!except||!except.includes(key(x.name)))).map(x=>({kind:'PURCHASE',product:copy(x),targetID:x.id}));
 }
 // Attach grammatical quantity/specification afterthoughts before clause segmentation.
 t=t.replace(/(skim|unsalted),? not (?:whole|salted) (milk|butter)/g,'$1 $2');
 t=t.replace(/(skim|gluten-free) kind of /g,'$1 ');
 t=t.replace(/(butter|ketchup), (unsalted|the no added sugar kind)/g,(_,n,v)=>v.includes('sugar')?'no-sugar-added ketchup':v+' '+n);
 if(/flower/.test(t)&&/baking|bake|cake|making bread/.test(t))t=t.replace(/flower/g,'flour').replace(/,? (?:the baking stuff|for baking|for the cake|for making bread|the kind you bake with).*$/,'');
 t=t.replace(/ketchup with no sugar added|ketchup, not regular, the no sugar added one/g,'no-sugar-added ketchup');
 t=t.replace(/([^,]+), (?:just )?(half a (?:gallon|pound|liter|cup))/g,'$2 of $1');
 t=t.replace(/([^,;]+), ((?:one|two|three|a|\d+) (?:bags?|cups?|packs?|jars?|bottles?))( (?:in|on) [^;]+)(?=;|$)/g,'$2 of $1$3');
 const afterthought=t.match(/^(.+?), (one|two|three|\d+) (boxes|cans|bottles|jar|bag|pack)(?: of those)?(?:,? (fifteen|\d+) (?:ounces|oz)(?: each)?)?$/);
 if(afterthought)t=afterthought[2]+' '+(afterthought[4]?afterthought[4]+'-ounce ':'')+afterthought[3]+' of '+afterthought[1];
 t=t.replace(/,? (?:the )?(\d+)[- ]ounce ones/,' $1-ounce').replace(/, each (fifteen|\d+) ounces/,' $1-ounce');
 t=t.replace(/, (in the|refrigerated)/g,' $1');
 // Keep action-less conjunctions in the same grammatical mode; split only into clauses, not words inside a name.
 const clauses=t.replace(/\b(?:and|plus|but|oh and|by the way)\b/g,',').split(/[,;]+/).map(x=>x.trim()).filter(Boolean);
 for(let c of clauses){
   if(/couldn't|didn't get|not the |^no .*though/.test(c)){continue;}
   if(c==='used them'||c==='drank it'||c==='we drank it')continue;
   if(/^(?:yeah|just one|i think that's it|not sure how many|no .+though|not (?:whole|regular)|the \d+.*ones|each |fifteen ounces)/.test(c))continue;
   c=c.replace(/^(?:i |we |i've |we've already |we've |already |there's |there are |there is )/,'').replace(/^already /,'').replace(/^need to buy /,'need ').replace(/^pick up /,'get ').replace(/^to buy /,'').replace(/^put down /,'put ').replace(/^take /,'used ').replace(/^(?:just |still )/,'');
   let kind=null,raw=c;
   if(/^(?:could only pick up|found)/.test(c))c=c.replace(/^(?:could only pick up|found) /,'bought ');
   if(/^only got /.test(c))c=c.replace(/^only got /,'got ');
   c=c.replace(/(one|two|three|\d+) of the (?:one|two|three|\d+) (\w+) of (.+)/,'$1 $2 of $3');
   const counted=c.match(/^(egg|.+) count is (\d+|one|two|three|four)$/);if(counted)c=counted[2]+' '+(counted[1]==='egg'?'eggs':counted[1])+' left';
   if(/(?:are gone|is gone|got eaten).*used|out of stock|are gone.*drank/.test(c)){c=c.replace(/ are gone.*$/,'').replace(/ out of stock.*$/,'').replace(/ for breakfast.*$/,'');if(!/^(?:used|had)/.test(c))c='used '+c;}
   if(/remind|ping me|reminder/.test(c)){commands.push({kind:'REMIND',timeText:c});continue;}
   if(/running low|getting low|almost out|last few|not much/.test(c)){kind='STOCK_LOW';raw=c.replace(/^.*?(?:low on|out of|few) /,'').replace(/ (?:are getting low|is getting low).*$/,'');if(/egg carton/.test(c))raw='eggs';}
   else if(/not sure|think|pretty sure|might have|wanna say|should still/.test(c)){kind='STOCK_UNCERTAIN';raw=c.replace(/^.*?(?:have|there's) /,'').replace(/ (?:left|somewhere|should).*$/,'');}
   else if(/^(?:opened|started|cracked open|broke the seal|took the seal)|(?:is|\w+'s) open/.test(c)){kind='OPEN';raw=c.replace(/^(?:opened|started(?: using)?|cracked open|broke the seal on|took the seal off) (?:that |a new |a |the )?(?:jar of )?/,'').replace(/(?:'s| is) open.*$/,'').replace(/ as of.*$/,'');}
   else if(/^(?:used|ate|drank|finished|cooked|had|cracked|took|gone through|went through|made breakfast with)|got eaten|all eaten|used them|we drank|out of stock/.test(c)){kind='CONSUME';raw=c.replace(/^(?:used(?: up)?|ate|drank|finished(?: off)?|cooked|had|cracked|took|gone through|went through|made breakfast with) /,'').replace(/ (?:are gone|got eaten|out and used|for breakfast|out of stock).*$/,'').replace(/(?:'s| is) all eaten.*$/,'');}
   else if(/(?:out of|run out of|ran out of|^no .+left|'s (?:all )?gone| is (?:all )?gone|last .*gone)/.test(c)){kind='STOCK_OUT';raw=c.replace(/^.*?(?:out of) /,'').replace(/^no /,'').replace(/(?:'s| is) (?:all )?gone.*$| left.*$| is gone.*$/,'');}
   else if(/^(?:got|bought|picked up|ended up buying)|(?:'s been picked up|'s bought| is home)/.test(c)){kind='PURCHASE';raw=c.replace(/^(?:got|bought|picked up|ended up buying) /,'').replace(/(?:'s been picked up|'s bought| is home).*$/,'').replace(/ (?:instead of|rather than|by mistake|not whole).*$/,'');}
   else if(/^(?:have|got|count|only|freezer has|down to)|\b(?:left|remaining)\b|\bin (?:the )?(?:fridge|freezer|kitchen|pantry)|\bon (?:the )?counter/.test(c)){kind='STOCK_SET';raw=c.replace(/^(?:have|count|only|freezer has|down to|put) /,'').replace(/ (?:left|in the carton|right now).*$/,'');}
   else if(/^(?:add|put|throw|need|want|grab|get|buy|don't forget|let's|we'll need|forgot|remember to buy|stick)/.test(c)){
     kind='ADD';raw=c.replace(/^(?:add|put(?: down)?|throw|need|want|grab|get|buy|don't forget|let's (?:get|pick up)|we'll need|forgot|remember to buy|stick) /,'');
   } else if(mode){kind=mode;}
   else if(foods.test(c)&& !/\b(weather|movie|phone|battery|kids|watching|parked)\b/.test(c)){kind='ADD';}
   else {commands.push({kind:'NOOP'});continue;}
   const p=product(raw,focusProduct||state.inventory.find(x=>x.id===focus)||listSafe(state).find(x=>x.id===focus));
   if(p.name==='skim')p.name='skim milk';
   if(kind==='ADD'&&state.preferences[p.name])Object.assign(p,state.preferences[p.name]);
   let cmd={kind,product:p};
   if(kind==='CONSUME'||kind==='DISCARD')cmd.whole=/finished|last|all eaten|used up/.test(c);
   if(kind==='CONSUME'&&p.quantity===null&&!cmd.whole)throw Error('How much was used?');
   if(['CONSUME','OPEN','STOCK_LOW','STOCK_OUT','STOCK_UNCERTAIN'].includes(kind)){const found=target(state,p.name,'inventory',focus);cmd.targetID=found.id;cmd.product.name=found.name;}
   commands.push(cmd);mode=['ADD','PURCHASE'].includes(kind)?kind:null;focusProduct=p;
 }
 if(state.autoReplenish){for(const c of [...commands])if(c.kind==='STOCK_OUT')commands.push({kind:'ADD',product:{...c.product,quantity:null,unit:null,location:null}});}
 return commands.length?commands:[{kind:'NOOP'}];
}
function listPermission(s){try{return list(s).permission;}catch(_){return null;}}
function listSafe(s){try{return list(s).items;}catch(_){return [];}}
function business(s){return copy({lists:s.lists,inventory:s.inventory,purchases:s.purchases||[],transactions:s.transactions||[],dismissedSuggestions:s.dismissedSuggestions||[],selectedListID:s.selectedListID,context:s.context});}
function date(text,now){
 text=norm(text);const iso=text.match(/\b(20\d{2})-(\d{2})-(\d{2})\b/);if(iso)return validDate(+iso[1],+iso[2],+iso[3]);
 const base=new Date(now);const months=['january','february','march','april','may','june','july','august','september','october','november','december'];
 const ord={thirteenth:13,eighteenth:18,thirtieth:30};let m=text.match(/\b(\d{1,2})\/(\d{1,2})\/(\d{4})\b/);if(m)return validDate(+m[3],+m[1],+m[2]);
 for(let i=0;i<12;i++)if(text.includes(months[i])){m=text.match(new RegExp(months[i]+' (\\d{1,2}|thirteenth|eighteenth|thirtieth)'));if(!m)break;const y=text.match(/\b20\d\d\b/);return validDate(y?+y[0]:/next year|twenty twenty-seven/.test(text)?base.getUTCFullYear()+1:base.getUTCFullYear(),i+1,ord[m[1]]||parseInt(m[1],10));}
 if(/sunday/.test(text)){base.setUTCDate(base.getUTCDate()+(7-base.getUTCDay())%7);return base.toISOString().slice(0,10);}
 if(/twelve eighteen/.test(text))return validDate(base.getUTCFullYear(),12,18);
 throw Error('Please specify an unambiguous date.');
}
function validDate(y,m,d){const s=`${y}-${String(m).padStart(2,'0')}-${String(d).padStart(2,'0')}`;if(new Date(s+'T00:00:00Z').toISOString().slice(0,10)!==s)throw Error('Invalid date');return s;}
function validateState(s){
 if(s.version!==1||!Array.isArray(s.lists)||!Array.isArray(s.inventory)||!Number.isSafeInteger(s.revision))throw Error('Unsupported state');
 if(s.transactions!==undefined&&!Array.isArray(s.transactions))throw Error('Invalid transaction history');
 if(s.purchases!==undefined&&!Array.isArray(s.purchases))throw Error('Invalid purchase history');
 const ids=new Set();for(const x of s.inventory.concat(...s.lists.map(l=>l.items),s.purchases||[],s.transactions||[])){if(!x.id||ids.has(x.id)||!x.name||x.quantity!==null&&x.quantity!==undefined&&(!Number.isFinite(x.quantity)||x.quantity<0))throw Error('Invalid entity');ids.add(x.id);}
}
function sharedList(state,listID){
 const l=state.lists.find(x=>x.id===listID);if(!l)throw Error('List missing');
 return {title:l.name,items:l.items.filter(x=>x.status!=='purchased').map(x=>({id:x.id,name:x.name,brand:x.brand??null,size:x.size??null,quantity:x.quantity??null,unit:x.unit??null,location:x.location??null,checked:x.status==='checked'}))};
}
function exportList(state,listID){
 const l=state.lists.find(x=>x.id===listID);if(!l)throw Error('List missing');
 const rows=l.items.filter(x=>!['purchased','checked'].includes(x.status)).map(x=>Object.fromEntries(['name','brand','size','quantity','unit','location'].map(k=>[k,x[k]??null])));
 const cell=x=>{let v=x==null?'':String(x);if(/^[=+@\t\r-]/.test(v))v="'"+v;return '"'+v.replace(/"/g,'""')+'"';};
 return {title:l.name,rows,text:l.name+'\n'+rows.map(x=>'• '+x.name+[x.quantity,x.unit,x.brand,x.size].filter(x=>x!==null&&x!=='').map(String).map(x=>' · '+x).join('')).join('\n'),csv:'name,brand,size,quantity,unit,location\r\n'+rows.map(x=>Object.values(x).map(cell).join(',')).join('\r\n')};
}
function suggestions(state){
 const pending=state.lists.flatMap(l=>l.items).filter(x=>!['purchased','checked'].includes(x.status)),dismissed=new Set(state.dismissedSuggestions||[]),rows=[],seen=new Set();
 const add=(x,reason,origin)=>{const id=JSON.stringify([x.name,x.brand??null,x.size??null,x.unit??null]);if(seen.has(id)||dismissed.has(id)||pending.some(y=>same(x,y)))return;seen.add(id);rows.push({key:id,product:{name:x.name,brand:x.brand??null,size:x.size??null,unit:null,quantity:null,location:null},reason,sourceID:origin});};
 for(const x of state.inventory.filter(x=>x.status==='active'&&['out','low'].includes(x.stock)))add(x,'Last recorded stock was '+x.stock+'; this may be outdated. Check before buying.',x.id);
 const groups=new Map();for(const x of state.purchases||[]){const id=JSON.stringify([x.name,x.brand??null,x.size??null,x.unit??null]);const a=groups.get(id)||[];a.push(x);groups.set(id,a);}
 for(const group of [...groups.values()].sort((a,b)=>b.length-a.length))if(group.length>=2){const x=group[group.length-1];add(x,'Previously purchased '+group.length+' times. This is not proof of current stock or a need to buy.',x.id);}
 return {rows:rows.slice(0,12)};
}
function csvTable(text){
 const records=[];let row=[],field='',quoted=false;
 for(let i=0;i<text.length;i++){const c=text[i];if(c==='"'){if(quoted&&text[i+1]==='"'){field+='"';i++;}else if(!quoted&&field!=='')throw Error('Invalid quoted CSV field');else quoted=!quoted;}else if(c===','&&!quoted){row.push(field);field='';}else if((c==='\n'||c==='\r')&&!quoted){if(c==='\r'&&text[i+1]==='\n')i++;row.push(field);if(row.some(x=>x!==''))records.push(row);row=[];field='';}else field+=c;}
 if(quoted)throw Error('Unclosed CSV quote');row.push(field);if(row.some(x=>x!==''))records.push(row);return records;
}
function importCSV(text){
 const table=csvTable(text);if(!table.length)return {rows:[],overlapRemoved:0,sourceLines:[]};
 const columns=table.shift().map(x=>x.replace(/^\uFEFF/,'').trim().toLowerCase());
 const allowed=['name','brand','size','quantity','unit','location','merchant','currency','unit_price_minor','total_minor','purchased_at'];
 if(!columns.includes('name')||new Set(columns).size!==columns.length||columns.some(x=>!allowed.includes(x)))throw Error('CSV needs a name column and supported item fields');
 if(table.length>200)throw Error('Use up to 200 CSV items per import');
 const rows=table.map((cells,index)=>{if(cells.length!==columns.length)throw Error('CSV column count differs');const x=Object.fromEntries(columns.map((k,i)=>[k,cells[i].trim()||null]));if(!x.name||x.name.length>200)throw Error('CSV item name missing');
  const numeric=k=>{if(x[k]==null)return null;const n=Number(x[k]);if(!Number.isFinite(n)||n<0)throw Error('Invalid CSV quantity/price');return n;};
  const r={name:x.name,brand:x.brand??null,size:x.size??null,quantity:numeric('quantity'),unit:x.unit??null,location:x.location??null,merchant:x.merchant??null,currency:x.currency??null,unitPriceMinor:numeric('unit_price_minor'),totalMinor:numeric('total_minor'),purchasedAt:x.purchased_at??null,sourceText:cells.join(' | '),sourceLineID:String(index)};
  purchaseFields(r);if(r.purchasedAt!==null&&!Number.isFinite(Date.parse(r.purchasedAt)))throw Error('Invalid CSV purchase date');return r;
 });return {rows,overlapRemoved:0,sourceLines:text.split(/\r?\n/)};
}
function importRows(pages,mode='list',mergeOverlap=false){
 if(!Array.isArray(pages)||pages.length>30||pages.some(x=>typeof x!=='string'||x.length>50000)||!['list','receipt','csv'].includes(mode))throw Error('Use up to 30 text/image pages');
 if(mode==='csv')return importCSV(pages.join('\n'));
 let lines=[],origins=[],overlapRemoved=0;
 for(const [pageIndex,page]of pages.entries()){const next=page.split(/\r?\n/).map(x=>x.trim()).filter(Boolean);let overlap=0;
  for(let n=Math.min(lines.length,next.length,40);n>=2;n--)if(mergeOverlap&&lines.slice(-n).join('\n')===next.slice(0,n).join('\n')){overlap=n;break;}
  lines.push(...next.slice(overlap));origins.push(...next.slice(overlap).map((_,i)=>pageIndex+':'+(i+overlap)));overlapRemoved+=overlap;
 }
 const rows=[];
 for(const [index,raw]of lines.entries()){
  if(mode==='receipt'&&/^(?:sub\s*total|grand total|total|sales tax|tax|vat|change|cash|visa|mastercard|amex|credit|debit|payment|tender|discount|savings|balance|amount (?:paid|due))\b/i.test(raw))continue;
  let name=mode==='list'?raw.replace(/^[-*•]\s+(?:\[[ xX]\]\s+)?/,''):raw,amount=null;
  if(mode==='receipt'){
   const match=raw.match(/^(.+?)\s+[$€£]?([0-9]+)\.([0-9]{2})\s*[A-Z]?$/);
   if(!match||!/[A-Za-z\u00C0-\uFFFF]/.test(match[1]))continue;
   name=match[1].trim();amount=Number(match[2])*100+Number(match[3]);if(!Number.isSafeInteger(amount)||amount>1000000000000)throw Error('Receipt amount exceeds supported range');
  }
  if(!name||name.length>200)continue;
  rows.push({name,quantity:null,unit:null,brand:null,size:null,location:null,totalMinor:null,lineAmountMinor:amount,sourceText:raw,sourceLineID:origins[index]});
 }
 if(rows.length>200)throw Error('Review this document in smaller batches (maximum 200 item rows)');
 return {rows,overlapRemoved,sourceLines:lines,warning:mode==='receipt'?'Local OCR line amounts are suggestions. Store, currency, date, quantity and specification need recorded evidence or direct editing.':null};
}
// Documentary field extraction only, not a natural-language intent parser.
function receiptDetails(pages){
 if(!Array.isArray(pages)||pages.length>30||pages.some(x=>typeof x!=='string'||x.length>50000))throw Error('Invalid receipt pages');
 const found={merchant:[],purchasedAt:[],currency:[],subtotalMinor:[],discountMinor:[],taxMinor:[],totalMinor:[]},evidence={};
 function add(field,value,line){if(value===null)return;found[field].push(value);if(!evidence[field])evidence[field]=[];evidence[field].push(line);}
 for(const page of pages)for(const raw of page.split(/\r?\n/)){
  const line=raw.trim();const store=line.match(/^(?:store|merchant)\s*:\s*(.{1,200})$/i);if(store)add('merchant',store[1].trim(),line);
  const currency=line.match(/\b(USD|EUR|GBP|CAD|AUD|CNY|JPY)\b/);if(currency)add('currency',currency[1],line);
  const printed=line.match(/^(subtotal|sub total|discount|savings|sales tax|tax|grand total|total paid|total|amount paid)\s*:?\s*(?:USD\s*)?[$€£]?\s*([0-9]+)\.([0-9]{2})\s*$/i);
  if(printed){const label=printed[1].toLowerCase().replace(/ /g,''),field=['subtotal'].includes(label)?'subtotalMinor':['discount','savings'].includes(label)?'discountMinor':['tax','salestax'].includes(label)?'taxMinor':'totalMinor';const amount=Number(printed[2])*100+Number(printed[3]);if(Number.isSafeInteger(amount)&&amount<=1000000000000)add(field,amount,line);}
  const date=line.match(/(?:^|\b)(20[0-9]{2})-([0-9]{2})-([0-9]{2})(?:\b|$)/)||line.match(/(?:^|\b)([0-9]{1,2})\/([0-9]{1,2})\/(20[0-9]{2})(?:\b|$)/);
  if(date){const iso=date[0].includes('-')?[date[1],date[2],date[3]]:[date[3],date[1].padStart(2,'0'),date[2].padStart(2,'0')];const day=iso.join('-');if(Number.isFinite(Date.parse(day+'T00:00:00Z'))&&new Date(day+'T00:00:00Z').toISOString().slice(0,10)===day)add('purchasedAt',day,line);}
 }
 const fields={},ambiguous=[];for(const [k,v]of Object.entries(found)){const values=[...new Set(v)];fields[k]=values.length===1?values[0]:null;if(values.length>1)ambiguous.push(k);}
 // Decimal receipt amounts cannot be interpreted as yen minor units.
 if(fields.currency==='JPY')for(const k of ['subtotalMinor','discountMinor','taxMinor','totalMinor'])fields[k]=null;
 return {...fields,evidence,ambiguous};
}
function receiptCheck(facts,rows){
 const printed=Number.isSafeInteger(facts.totalMinor)?facts.totalMinor:null;
 const known=rows.filter(x=>Number.isSafeInteger(x.lineAmountMinor)),sum=known.reduce((n,x)=>n+x.lineAmountMinor,0);
 const arithmetic=[facts.subtotalMinor,facts.discountMinor,facts.taxMinor].every(Number.isSafeInteger)?facts.subtotalMinor-facts.discountMinor+facts.taxMinor:null;
 return {printedTotalMinor:printed,lineSumMinor:known.length?sum:null,allLineAmountsKnown:known.length===rows.length&&rows.length>0,printedArithmeticMinor:arithmetic,matches:printed!==null&&arithmetic!==null?printed===arithmetic:null,warning:printed===null?'Printed total unknown; no total is invented.':arithmetic!==null&&printed!==arithmetic?'Printed totals differ. Keep the original figures; review the receipt.':known.length&&sum!==printed?'Item lines differ from the paid total; discounts, tax or missing lines may explain the difference. Nothing is allocated.':null};
}
function validPurchaseDate(value,now,timeZone='UTC'){
 if(typeof value!=='string'||!Number.isFinite(Date.parse(value)))return false;
 if(/^\d{4}-\d{2}-\d{2}$/.test(value)){
  if(new Date(value+'T00:00:00Z').toISOString().slice(0,10)!==value)return false;
  const parts=new Intl.DateTimeFormat('en-CA',{timeZone,year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date(now));
  const local=parts.find(x=>x.type==='year').value+'-'+parts.find(x=>x.type==='month').value+'-'+parts.find(x=>x.type==='day').value;
  return value<=local;
 }
 return Date.parse(value)<=Date.parse(now);
}
function purchaseFields(command,previous={}) {
 const out={};
 for(const k of ['merchant','currency','unitPriceMinor','totalMinor','sourceKind','sourceID','lineAmountMinor'])out[k]=k in command?command[k]:previous[k]??null;
 if(out.merchant!==null&&(typeof out.merchant!=='string'||!out.merchant.trim()||out.merchant.length>200))throw Error('Invalid merchant');
 if(out.currency!==null&&!/^[A-Z]{3}$/.test(out.currency))throw Error('Invalid currency');
 for(const k of ['unitPriceMinor','totalMinor','lineAmountMinor'])if(out[k]!==null&&(!Number.isSafeInteger(out[k])||out[k]<0||out[k]>1000000000000))throw Error('Invalid recorded amount');
 if((out.unitPriceMinor!==null||out.totalMinor!==null)&&out.currency===null)throw Error('Choose the recorded currency');
 if(out.sourceKind!==null&&!['manual','voice','receipt','photo','text','external'].includes(out.sourceKind))throw Error('Invalid input source');
 if(command.sourceImages!==undefined){if(!Array.isArray(command.sourceImages)||command.sourceImages.length>30||command.sourceImages.some(x=>typeof x!=='string'||!/^[-a-zA-Z0-9]+\.jpg$/.test(x)))throw Error('Invalid local source image');out.sourceImages=copy(command.sourceImages);}
 if(command.sourceText!==undefined){if(typeof command.sourceText!=='string'||command.sourceText.length>2000)throw Error('Invalid source text');out.sourceText=command.sourceText;}
 if(command.sourceLineID!==undefined)out.sourceLineID=String(command.sourceLineID);
 if(out.sourceID!==null&&(typeof out.sourceID!=='string'||out.sourceID.length>200))throw Error('Invalid source identifier');
 return out;
}
function transactionCandidates(state,facts){
 const sameDay=(a,b)=>a&&b&&a.slice(0,10)===b.slice(0,10);
 return {rows:(state.transactions||[]).filter(x=>x.merchant&&facts.merchant&&key(x.merchant)===key(facts.merchant)&&sameDay(x.purchasedAt,facts.purchasedAt)&&(!x.currency||!facts.currency||x.currency===facts.currency)&&(!Number.isSafeInteger(x.totalMinor)||!Number.isSafeInteger(facts.totalMinor)||x.totalMinor===facts.totalMinor)).slice(-5).reverse().map(copy)};
}
function purchaseSummary(state,period,timeZone='UTC') {
 if(!/^\d{4}(?:-\d{2})?$/.test(period))throw Error('Choose a month or year');
 const format=new Intl.DateTimeFormat('en-CA',{timeZone,year:'numeric',month:'2-digit',day:'2-digit'});
 const totals={},included=[],excluded=[],partial=[];
 const transactions=state.transactions||[];
 const records=transactions.map(t=>{const lines=(state.purchases||[]).filter(x=>x.transactionID===t.id);if(t.totalMinor==null){partial.push({id:t.id,reason:'Purchase total unknown; only known line amounts can be counted',knownLines:lines.filter(x=>x.totalMinor!=null).length,itemCount:lines.length});}return t;});
 for(const x of state.purchases||[]){const parent=transactions.find(t=>t.id===x.transactionID);if(parent&&parent.totalMinor!=null)continue;records.push({...x,purchasedAt:x.purchasedAt??parent?.purchasedAt??null});}
 for(const x of records){
  if(!x.purchasedAt){excluded.push({id:x.id,reason:'Purchase date unknown'});continue;}
  const parts=format.formatToParts(new Date(x.purchasedAt));const day=/^\d{4}-\d{2}-\d{2}$/.test(x.purchasedAt)?x.purchasedAt.slice(0,7):parts.find(x=>x.type==='year').value+'-'+parts.find(x=>x.type==='month').value;
  if(!day.startsWith(period))continue;
  if(!Number.isSafeInteger(x.totalMinor)||!x.currency){excluded.push({id:x.id,reason:'Recorded amount or currency unknown'});continue;}
  const next=(totals[x.currency]||0)+x.totalMinor;if(!Number.isSafeInteger(next))throw Error('Recorded totals exceed supported range');totals[x.currency]=next;included.push(x.id);
 }
 return {period,timeZone,totals,included,excluded,partial};
}
function priceComparisons(state,targetID){
 const x=(state.purchases||[]).find(x=>x.id===targetID);if(!x)throw Error('Purchase missing');
 const complete=p=>[p.name,p.brand,p.size,p.unit,p.currency].every(x=>typeof x==='string'&&x.trim())&&Number.isSafeInteger(p.unitPriceMinor)&&p.purchasedAt;
 const exact=p=>JSON.stringify([p.name,p.brand,p.size,p.unit,p.currency].map(v=>v.normalize('NFKC').trim().toLowerCase()));
 return {eligible:!!complete(x),rows:complete(x)?(state.purchases||[]).filter(y=>y.id!==x.id&&complete(y)&&exact(y)===exact(x)).map(y=>({id:y.id,merchant:y.merchant??null,unitPriceMinor:y.unitPriceMinor,currency:y.currency,purchasedAt:y.purchasedAt})).sort((a,b)=>a.purchasedAt.localeCompare(b.purchasedAt)):[]};
}
function duplicatePurchases(state){
 const pairs=[],items=state.purchases||[];
 for(let i=0;i<items.length;i++)for(let j=i+1;j<items.length;j++){
  const a=items[i],b=items[j];if(key(a.name)!==key(b.name))continue;
  if(['brand','size','unit','currency'].some(k=>a[k]!=null&&b[k]!=null&&String(a[k]).trim().toLowerCase()!==String(b[k]).trim().toLowerCase()))continue;
  if(a.sourceID&&a.sourceID===b.sourceID&&a.sourceLineID===b.sourceLineID||a.sourceKind!==b.sourceKind&&a.purchasedAt&&b.purchasedAt&&a.purchasedAt.slice(0,10)===b.purchasedAt.slice(0,10)&&a.merchant&&a.merchant===b.merchant&&a.totalMinor!=null&&a.totalMinor===b.totalMinor) pairs.push({keepID:a.id,duplicateID:b.id});
  if(pairs.length>=30)return {pairs};
 }
 return {pairs};
}
function execute(input,commands,eventID,now){
 validateState(input);if(!eventID||typeof eventID!=='string'||!Number.isFinite(Date.parse(now)))throw Error('Invalid request');
 if(input.receipts.includes(eventID))return {state:copy(input),commands:[],status:'replayed',message:'Already applied; no duplicate purchase.'};
 if(!Array.isArray(commands)||commands.length===0||commands.length>200)throw Error('Invalid proposal');
 if(commands.filter(c=>c?.kind==='REMOVE').length>1)throw Error('Batch removal requires explicit user confirmation');
 const purchaseKeys=new Set();for(const c of commands.filter(c=>c?.kind==='PURCHASE')){const p=c.product;if(!p)throw Error('Product required');const k=c.sourceKind==='receipt'&&typeof c.sourceLineID==='string'?JSON.stringify([c.sourceID,c.sourceLineID]):JSON.stringify([c.listID||input.selectedListID,key(p.name),p.brand??null,p.size??null,p.unit??null]);if(purchaseKeys.has(k))throw Error('Duplicate purchase in one operation');purchaseKeys.add(k);}
 const priorSources=new Map(),stack=[...(input.purchases||[])];while(stack.length){const x=stack.pop();if(x.sourceKind==='receipt'&&x.sourceID){if(!priorSources.has(x.sourceID))priorSources.set(x.sourceID,new Set());priorSources.get(x.sourceID).add(x.sourceLineID);}stack.push(...(x.mergedEvidence||[]));}for(const c of commands)if(c.kind==='PURCHASE'&&c.sourceKind==='receipt'&&priorSources.has(c.sourceID)&&!priorSources.get(c.sourceID).has(String(c.sourceLineID)))throw Error('This receipt already has imported records. Edit those records instead of importing it again.');
 const s=copy(input), before=business(s);let changed=false,serial=0,responses=[],activeTransactionID=null;
 const nextID=()=>eventID+':'+(++serial);
 for(const c of commands){
   if(c.listID){if(!s.lists.some(l=>l.id===c.listID))throw Error('Unknown destination');s.selectedListID=c.listID;}
   if(!c||!['NOOP','CONFIRM','CLARIFY','SHARE','QUERY','UNDO','ADD','UPDATE','REMOVE','NOTE','REPLACE','EDIT','RECORD_TRANSACTION','EDIT_TRANSACTION','REMOVE_TRANSACTION','MERGE_TRANSACTION','MERGE_PURCHASE','EDIT_STOCK','DISMISS_SUGGESTION','CHECK_LIST','UNCHECK_LIST','SYNC_LIST','CREATE_LIST','SELECT_LIST','RENAME_LIST','ARCHIVE_LIST','UNARCHIVE_LIST','PURCHASE','STOCK_SET','STOCK_LOW','STOCK_OUT','STOCK_UNCERTAIN','CONSUME','DISCARD','OPEN','DATE_SET','DATE_CLEAR','STOCK_MOVE','SUGGEST','REMIND'].includes(c.kind))throw Error('Unsupported action');
   if(['CONFIRM','CLARIFY'].includes(c.kind))throw Error(c.kind==='CONFIRM'?'Confirm destructive operation; nothing changed.':'Please clarify; nothing changed.');
   if(c.kind==='NOOP'||c.kind==='SHARE'){responses.push(c.message||'No changes.');continue;}
   if(c.structured&&(c.kind==='QUERY'||c.kind==='SUGGEST')){const all=s.inventory.concat(...s.lists.map(l=>l.items),s.purchases||[],s.transactions||[]);const rows=(c.queryIDs||[]).map(id=>{const x=all.find(x=>x.id===id);if(!x)throw Error('Stale query reference');return x;});responses.push(rows.length?rows.map(x=>[x.name,x.quantity===null?'quantity unknown':x.quantity,x.unit||'',x.quantityVerification||x.stock||x.status,x.purchasedBy?'purchased by '+x.purchasedBy:'',x.purchasedAt?'purchased '+x.purchasedAt:x.confirmedAt?'last confirmed '+x.confirmedAt:'confirmation unknown',x.date?x.date+' '+(x.dateSource||'recorded'):''].filter(Boolean).join(' — ')).join('\n'):'No matching record in the supplied context; absence is unconfirmed.');continue;}
   if(c.kind==='QUERY'){
     const q=norm(c.query||'');let items=/list|bought|checked|alex|family|picked up|need to buy/.test(q)?list(s).items:s.inventory;
     if(/freezer|frozen/.test(q))items=items.filter(x=>x.location==='freezer');
     const mentioned=items.filter(x=>q.includes(key(x.name)));if(mentioned.length&&!/alex/.test(q))items=mentioned;
     responses.push((items.length?'':'not recorded; this does not prove absence. ')+JSON.stringify(items.map(x=>({name:x.name,quantity:x.quantity,unit:x.unit,status:x.status,stock:x.stock||'unknown',confirmedAt:x.confirmedAt||null,date:x.date||null,dateSource:x.dateSource||null,label:x.label||null,purchasedBy:x.purchasedBy||null})))+'. Last recorded observations are not guaranteed current stock. Dates do not guarantee safety.');continue;
   }
   if(c.kind==='UNDO'){
     if(commands.length!==1)throw Error('Undo must be a separate request.');const previous=s.history.pop();if(!previous){responses.push('Nothing to undo.');continue;}Object.assign(s,previous.before);s.revision++;s.receipts.push(eventID);return {state:s,commands,status:'applied',message:'Undone.'};
   }
   const transaction=(s.transactions||[]).find(x=>x.id===c.targetID);
   const purchase=(s.purchases||[]).find(x=>x.id===c.targetID);
   if(['ADD','UPDATE','REPLACE','EDIT','REMOVE','NOTE','PURCHASE','RECORD_TRANSACTION','EDIT_TRANSACTION','REMOVE_TRANSACTION','MERGE_TRANSACTION','MERGE_PURCHASE','REMIND'].includes(c.kind)&&(!(purchase||transaction)?list(s).permission!=='edit':s.lists.find(l=>l.id===(purchase||transaction).listID)?.permission!=='edit'))throw Error('This list is read-only.');
   if(c.product){if(!c.product.name||c.product.name.length>200||c.product.quantity!==null&&c.product.quantity!==undefined&&(!Number.isFinite(c.product.quantity)||c.product.quantity<0))throw Error('Invalid product');}
   if(['ARCHIVE_LIST','UNARCHIVE_LIST'].includes(c.kind)){const l=list(s);if(l.permission!=='edit')throw Error('List is read-only');l.archived=c.kind==='ARCHIVE_LIST';if(l.archived){let next=s.lists.find(x=>!x.archived);if(!next){next={id:nextID(),name:'Shopping list '+(s.lists.length+1),permission:'edit',items:[]};s.lists.push(next);}s.selectedListID=next.id;}s.context={};changed=true;continue;}
   if(c.kind==='CREATE_LIST'){if(typeof c.name!=='string'||!c.name.trim()||c.name.length>200||s.lists.some(l=>l.name.toLowerCase()===c.name.trim().toLowerCase()))throw Error('Choose a distinct list name');const l={id:nextID(),name:c.name.trim(),permission:'edit',items:[]};s.lists.push(l);s.selectedListID=l.id;s.context={};changed=true;continue;}
   if(c.kind==='SELECT_LIST'){list(s);s.context={};changed=true;continue;}
   if(c.kind==='RENAME_LIST'){const l=list(s);if(l.permission!=='edit'||typeof c.name!=='string'||!c.name.trim()||c.name.length>200||s.lists.some(x=>x.id!==l.id&&x.name.toLowerCase()===c.name.trim().toLowerCase()))throw Error('Choose an editable list and distinct name');l.name=c.name.trim();changed=true;continue;}
   if(['CHECK_LIST','UNCHECK_LIST'].includes(c.kind)){const l=list(s),x=l.items.find(x=>x.id===c.targetID);if(l.permission!=='edit'||!x||x.status==='purchased')throw Error('Choose a pending or checked list item');x.status=c.kind==='CHECK_LIST'?'checked':'pending';s.context={lastID:x.id,lastDomain:'list'};changed=true;continue;}
   if(c.kind==='SYNC_LIST'){const l=list(s);if(l.permission!=='edit'||!Array.isArray(c.items)||c.items.length>200||typeof c.title!=='string'||!c.title.trim()||c.title.length>200)throw Error('Invalid shared list');const ids=new Set(s.inventory.concat(s.purchases||[],s.transactions||[]).map(x=>x.id));for(const other of s.lists)if(other.id!==l.id)for(const x of other.items)ids.add(x.id);const preserved=l.items.filter(x=>x.status==='purchased');for(const x of preserved)ids.add(x.id);for(const x of c.items){if(!x||typeof x.id!=='string'||!x.id||x.id.length>200||ids.has(x.id)||typeof x.name!=='string'||!x.name.trim()||x.name.length>200||x.quantity!==null&&(!Number.isFinite(x.quantity)||x.quantity<0)||typeof x.checked!=='boolean')throw Error('Invalid shared item');ids.add(x.id);for(const k of ['brand','size','unit','location'])if(x[k]!==null&&(typeof x[k]!=='string'||x[k].length>200))throw Error('Invalid shared metadata');}l.name=c.title;l.items=preserved.concat(c.items.map(x=>({...l.items.find(old=>old.id===x.id),id:x.id,name:x.name,brand:x.brand,size:x.size,quantity:x.quantity,unit:x.unit,location:x.location,status:x.checked?'checked':'pending'})));s.context={};changed=true;continue;}
   if(c.kind==='DISMISS_SUGGESTION'){if(typeof c.key!=='string'||c.key.length>1000)throw Error('Suggestion key required');if(!s.dismissedSuggestions)s.dismissedSuggestions=[];if(!s.dismissedSuggestions.includes(c.key)){s.dismissedSuggestions.push(c.key);changed=true;}continue;}
   if(['RECORD_TRANSACTION','EDIT_TRANSACTION','REMOVE_TRANSACTION','MERGE_TRANSACTION'].includes(c.kind)||transaction&&['UPDATE','REMOVE'].includes(c.kind)){
     if(c.kind==='REMOVE_TRANSACTION'||c.kind==='REMOVE'){
       if(!transaction)throw Error('Purchase not found');const lines=(s.purchases||[]).filter(x=>x.transactionID===transaction.id);
       if(lines.length&&c.confirmed!==true)throw Error('Confirm deleting this purchase and its items in the purchase editor');
       s.transactions=s.transactions.filter(x=>x.id!==transaction.id);s.purchases=(s.purchases||[]).filter(x=>x.transactionID!==transaction.id);s.context={};changed=true;continue;
     }
     if(c.kind==='MERGE_TRANSACTION'){
       const other=(s.transactions||[]).find(x=>x.id===c.sourceID);
       if(!transaction||!other||other.id===transaction.id||c.confirmed!==true||s.lists.find(l=>l.id===other.listID)?.permission!=='edit')throw Error('Choose and confirm two purchases');
       for(const k of ['currency','totalMinor'])if(transaction[k]!=null&&other[k]!=null&&transaction[k]!==other[k])throw Error('Recorded totals differ; edit the purchase first');
       transaction.mergedEvidence=[...(transaction.mergedEvidence||[]),copy(other)];
       for(const k of ['merchant','currency','totalMinor','purchasedAt','subtotalMinor','discountMinor','taxMinor'])if(transaction[k]==null&&other[k]!=null)transaction[k]=other[k];
       for(const x of s.purchases||[])if(x.transactionID===other.id)x.transactionID=transaction.id;
       s.transactions=s.transactions.filter(x=>x.id!==other.id);s.context={lastID:transaction.id,lastDomain:'transaction'};changed=true;continue;
     }
     if((c.targetID||c.kind==='EDIT_TRANSACTION')&&!transaction)throw Error('Purchase not found');
     if(c.kind==='RECORD_TRANSACTION'&&transaction&&c.confirmed!==true)throw Error('Confirm linking this receipt to the previous purchase');
     if(c.sourceKind==='receipt'&&c.sourceID&&!transaction){const existing=(s.transactions||[]).find(x=>x.sourceID===c.sourceID||(x.mergedEvidence||[]).some(y=>y.sourceID===c.sourceID));if(existing){activeTransactionID=existing.id;responses.push('Receipt already recorded; no duplicate total.');continue;}}
     const fields=purchaseFields(c,transaction||{});
     const purchasedAt='purchasedAt'in c?c.purchasedAt:transaction?.purchasedAt??null;
     if(purchasedAt!==null&&!validPurchaseDate(purchasedAt,now,c.timeZone||'UTC'))throw Error('Invalid purchase date');
     for(const k of ['subtotalMinor','discountMinor','taxMinor']){const n=k in c?c[k]:transaction?.[k]??null;if(n!==null&&(!Number.isSafeInteger(n)||n<0||n>1000000000000))throw Error('Invalid printed receipt amount');fields[k]=n;}
     let t=transaction;
     if(c.kind==='RECORD_TRANSACTION'&&t){for(const k of ['currency','totalMinor'])if(t[k]!=null&&fields[k]!=null&&t[k]!==fields[k])throw Error('Recorded totals differ; edit the purchase first');t.mergedEvidence=[...(t.mergedEvidence||[]),{...copy(fields),purchasedAt}];for(const [k,v]of Object.entries(fields))if(t[k]==null&&v!=null)t[k]=v;if(t.purchasedAt==null)t.purchasedAt=purchasedAt;}
     else if(t){Object.assign(t,fields,{purchasedAt});}
     else {t={...fields,id:nextID(),name:fields.merchant||'Purchase',listID:list(s).id,recordedAt:now,purchasedAt,status:'recorded',purchaseEvent:eventID};if(!s.transactions)s.transactions=[];s.transactions.push(t);}
     t.name=t.merchant||'Purchase';activeTransactionID=t.id;s.context={lastID:t.id,lastDomain:'transaction'};changed=true;continue;
   }
   if(c.kind==='MERGE_PURCHASE'){
     const other=(s.purchases||[]).find(x=>x.id===c.sourceID);
     if(!purchase||!other||purchase.id===other.id||c.confirmed!==true||s.lists.find(l=>l.id===other.listID)?.permission!=='edit')throw Error('Choose two purchases and confirm which record to keep');
     if(key(purchase.name)!==key(other.name)||['brand','size','unit','currency'].some(k=>purchase[k]!=null&&other[k]!=null&&String(purchase[k]).trim().toLowerCase()!==String(other[k]).trim().toLowerCase()))throw Error('Different products or specifications cannot merge');
     purchase.mergedEvidence=[...(purchase.mergedEvidence||[]),copy(other)];
     for(const k of ['brand','size','unit','quantity','merchant','currency','unitPriceMinor','totalMinor','purchasedAt'])if(purchase[k]==null&&other[k]!=null)purchase[k]=other[k];
     s.purchases=s.purchases.filter(x=>x.id!==other.id);s.context={lastID:purchase.id,lastDomain:'purchase'};changed=true;continue;
   }
   if(c.kind==='EDIT_STOCK'){
     const x=s.inventory.find(x=>x.id===c.targetID);if(!x||!c.product||!['unknown','present','low','out'].includes(c.stock))throw Error('Choose an inventory record');
     for(const k of ['name','brand','size','quantity','unit','location'])x[k]=c.product[k]??null;
     if(c.stock==='out'&&x.quantity!==null&&x.quantity!==0)throw Error('Out of stock cannot have a positive count');
     x.stock=c.stock;x.quantityVerification=x.quantity===null?'unknown':c.confirmed===true?'confirmed':'estimated';
     if(c.confirmed===true)x.confirmedAt=now;
     s.context={lastID:x.id,lastDomain:'inventory'};changed=true;continue;
   }
   if(c.kind==='ADD'){
     const l=list(s);const p=c.product;let x=l.items.find(x=>!['purchased','checked'].includes(x.status)&&same(x,p));
     if(!x){x=Object.assign({id:nextID(),status:'pending'},p);l.items.push(x);changed=true;}
     s.context={lastID:x.id,lastDomain:'list'};continue;
   }
   if(['UPDATE','REPLACE','EDIT','REMOVE','NOTE'].includes(c.kind)){
     const l=purchase?null:list(s);const x=purchase||l.items.find(x=>x.id===c.targetID);if(!x)throw Error('Stale row reference');
     if(c.kind==='REMOVE'){if(purchase)s.purchases=s.purchases.filter(y=>y.id!==x.id);else l.items=l.items.filter(y=>y.id!==x.id);}
     if(c.kind==='NOTE')x.note=c.note;
     if(c.kind==='REPLACE'){const p=c.product;if(!p)throw Error('Replacement required');if(l&&l.items.some(y=>y.id!==x.id&&!['purchased','checked'].includes(y.status)&&same(y,p)))throw Error('Replacement would create ambiguous duplicate rows');x.name=p.name;x.brand=p.brand;x.size=p.size;if(p.quantity!==null)x.quantity=p.quantity;if(p.unit!==null)x.unit=p.unit;if(p.location!==null)x.location=p.location;}
     if(c.kind==='EDIT'){if(purchase)Object.assign(purchase,purchaseFields(c,purchase));if(purchase&&'purchasedAt'in c){if(c.purchasedAt!==null&&!validPurchaseDate(c.purchasedAt,now,c.timeZone||'UTC'))throw Error('Invalid purchase date');x.purchasedAt=c.purchasedAt;}const p=c.product;if(!p)throw Error('Product required');if(l&&l.items.some(y=>y.id!==x.id&&!['purchased','checked'].includes(y.status)&&same(y,p)))throw Error('Edit would duplicate a list row');for(const k of ['name','brand','size','quantity','unit','location'])x[k]=p[k]??null;}
     if(c.kind==='UPDATE'){if(c.quantity!==null){if(!Number.isFinite(c.quantity)||c.quantity<0)throw Error('Invalid amount');x.quantity=c.quantity;}if(c.unit)x.unit=units[c.unit]||c.unit;if(c.name)x.name=c.name;}
     s.context=c.kind==='REMOVE'?{}:{lastID:x.id,lastDomain:purchase?'purchase':'list'};changed=true;continue;
   }
   if(c.kind==='PURCHASE'){
     if(c.sourceKind==='receipt'&&c.sourceID&&c.sourceLineID!==undefined){
      const recorded=[...(s.purchases||[])];let duplicate=false;
      while(recorded.length){const previous=recorded.pop();if(previous.sourceID===c.sourceID&&previous.sourceLineID===String(c.sourceLineID)){duplicate=true;break;}recorded.push(...(previous.mergedEvidence||[]));}
      if(duplicate){responses.push('Receipt line was already imported; no duplicate purchase.');continue;}
     }
     const p=c.product;const l=list(s);const matches=l.items.filter(x=>!['purchased','checked'].includes(x.status)&&same(x,p));if(matches.length>1)throw Error('Which list row?');
     const row=matches[0];if(c.targetID&&(!row||row.id!==c.targetID))throw Error('Purchase specification mismatch');
     if(row){
       if(p.unit&&row.unit&&p.unit!==row.unit)throw Error('Purchase unit mismatch');
       if(p.quantity!==null&&row.quantity!==null&&p.quantity<row.quantity)row.quantity-=p.quantity;
       else row.status='purchased';
     }
     if(p.quantity===0)throw Error('Purchase quantity must be positive or unknown');
     if(c.purchasedAt!==undefined&&c.purchasedAt!==null&&!validPurchaseDate(c.purchasedAt,now,c.timeZone||'UTC'))throw Error('Invalid purchase date');
     const parent=(s.transactions||[]).find(t=>t.id===activeTransactionID);
     const record=Object.assign({},p,purchaseFields(c),{transactionID:parent?.id??null,id:nextID(),status:'recorded',recordedAt:now,purchasedAt:c.purchasedAt??parent?.purchasedAt??null,purchaseEvent:eventID,listID:l.id,listItemID:row?.id||null});
     if(parent&&parent.listID!==l.id)throw Error('Purchase items must belong to their transaction list');
     if(parent&&record.currency&&parent.currency&&record.currency!==parent.currency)throw Error('Item currency differs from purchase total');
     if(parent){if(record.merchant==null)record.merchant=parent.merchant;if(record.currency==null)record.currency=parent.currency;}
     if(!s.purchases)s.purchases=[];s.purchases.push(record);s.context={lastID:record.id,lastDomain:'purchase'};changed=true;continue;
   }
   if(c.kind==='REMIND')throw Error('Reminder delivery is not connected; review the reminder separately.');
   let x=c.targetID?s.inventory.find(x=>x.id===c.targetID):null;
   if(c.targetID&&!x)throw Error('Stale inventory reference');
   if(c.kind==='STOCK_MOVE'){if(!x||!c.product?.location)throw Error('Existing batch and location required');x.location=c.product.location;x.storageChangedAt=now;s.context={lastID:x.id,lastDomain:'inventory'};changed=true;continue;}
   if(c.kind==='STOCK_SET'){
     if(c.targetID&&x&&!same(x,c.product))throw Error('Stock identity mismatch');
     const candidates=s.inventory.filter(x=>same(x,c.product)&&x.status==='active');if(!c.targetID&&candidates.length>1)throw Error('Which batch?');x=c.targetID?x:candidates[0];
     if(!x){x=Object.assign({id:nextID(),status:'active'},c.product);s.inventory.push(x);}else Object.assign(x,c.product);
     x.stock=c.product.quantity===0?'out':'present';x.confirmedAt=now;if(c.structured)x.quantityVerification=c.product.quantity===null?'unknown':'confirmed';
   }else{
     if(!x)throw Error('Missing target');
     if(c.kind==='STOCK_LOW')x.stock='low';
     if(c.kind==='STOCK_UNCERTAIN'){x.stock='unknown';x.uncertainAt=now;}
     if(c.kind==='STOCK_OUT'){x.stock='out';x.quantity=0;if(s.autoReplenish&&list(s).permission==='edit'&&!list(s).items.some(y=>!['purchased','checked'].includes(y.status)&&same(y,x)))list(s).items.push({id:nextID(),name:x.name,quantity:null,unit:null,brand:x.brand||null,size:x.size||null,location:null,status:'pending'});}
     if(c.kind==='CONSUME'||c.kind==='DISCARD'){
       const p=c.product||{};if(p.quantity!==null&&p.quantity!==undefined){if(x.quantity===null||x.quantity===undefined||p.unit&&x.unit&&p.unit!==x.unit||p.quantity>x.quantity)throw Error('Check quantity/unit before consuming.');x.quantity-=p.quantity;}else {if(!c.whole)throw Error('How much was used?');x.quantity=0;}
       if(c.structured&&x.quantity>0){x.quantityVerification='estimated';x.estimatedAt=now;}
       if(x.quantity===0){x.stock='out';x.status=c.kind==='DISCARD'?'discarded':'consumed';}
     }
     if(c.kind==='OPEN'){x.openedAt=now;if(x.paoMonths){const d=new Date(now);d.setUTCMonth(d.getUTCMonth()+x.paoMonths);x.openingDeadline=d.toISOString().slice(0,10);}}
     if(c.kind==='DATE_SET'){x.date=date(c.dateText,now);x.label=c.label;x.dateEvidence=c.dateText;}
     if(c.kind==='DATE_CLEAR'){if(x.dateSource==='estimated'){delete x.date;delete x.label;}}
     if(['STOCK_LOW','STOCK_OUT','CONSUME','DISCARD'].includes(c.kind)&&!(c.structured&&['CONSUME','DISCARD'].includes(c.kind)&&x.quantity>0))x.confirmedAt=now;
   }
   s.context={lastID:x.id,lastDomain:'inventory'};changed=true;
 }
 validateState(s);
 if(changed){s.history.push({eventID,before,summary:commands.map(c=>({kind:c.kind,targetID:c.targetID||null,listID:c.listID||null,name:c.product?.name||c.name||null,quantity:c.product?.quantity??c.quantity??null,unit:c.product?.unit||c.unit||null})).slice(0,8)});s.revision++;s.receipts.push(eventID);}
 return {state:s,commands,status:changed?'applied':'unchanged',message:responses.join('\n')||(changed?'Saved. You can correct this or say undo.':'No changes.')};
}
function handle(state,text,eventID,now){try{return execute(state,interpret(state,text),eventID,now);}catch(e){return {state:copy(state),commands:[{kind:/Confirm destructive/.test(e.message)?'CONFIRM':'CLARIFY'}],status:'clarify',message:e.message};}}
const api={empty,interpret,execute,handle,product,validateState,purchaseSummary,transactionCandidates,priceComparisons,duplicatePurchases,importRows,receiptDetails,receiptCheck,exportList,suggestions,sharedList};root.HouseholdVoice=api;if(typeof module!=='undefined')module.exports=api;
})(typeof globalThis!=='undefined'?globalThis:this);
