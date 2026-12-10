// Authored from scenario setup/expected_behavior ONLY after interpreter hash freeze.
// No heldout utterances used as implementation rules or prompts.
const {row,now}=require('./development-fixtures.cjs');const fixtures={};
const f=(id,list,inventory,expectedList,expectedInventory,extra={})=>fixtures[id]={list,inventory,expectedList,expectedInventory,...extra};
f('add-03',[],[],[row('whole milk',2,'gallon')],[],{entities:['whole milk']});
f('add-09',[],[],[row('mac and cheese')],[],{entities:['mac and cheese']});
f('edit-03',[row('regular coke')],[],[row('coke zero')],[],{entities:['coke zero']});
f('edit-09',[row('whole milk'),row('skim milk')],[],null,[],{entities:[]});
f('stock-03',[],[],[],[row('tuna',2,'can',{location:'pantry',stock:'present'})],{entities:['tuna']});
f('stock-09',[],[row('chicken',1,'pack',{location:'fridge'})],[],[row('chicken',1,'pack',{location:'freezer'})],{entities:['chicken']});
f('purchase-03',[],[],[],[row('avocados',2,null,{stock:'present'})],{entities:['avocados']});
f('purchase-09',[row('chicken')],[],[row('chicken',null,null,{status:'purchased'})],[row('chicken',null,null,{location:'freezer',stock:'present'})],{entities:['chicken']});
f('consume-03',[],[row('chicken',1,'pack')],[],[row('chicken',0,'pack',{stock:'out',status:'discarded'})],{entities:['chicken']});
f('consume-09',[],[row('contact lens solution',1,'bottle')],[],[row('contact lens solution',1,'bottle',{openedAt:now})],{entities:['contact lens solution']});
f('query-03',[row('eggs'),row('bread')],[],null,[],{entities:[],response:['eggs','bread']});
f('query-09',[],[row('eggs',null,null,{stock:'low',confirmedAt:'2026-12-09T12:00:00Z'}),row('milk',null,null,{confirmedAt:'2026-10-26T12:00:00Z'}),row('bread',null,null,{stock:'present',confirmedAt:'2026-12-09T12:00:00Z'})],[],null,{entities:[],response:['eggs','uncertain']});
f('expiry-03',[],[row('milk',null,null,{date:'2026-12-14',label:'useBy'}),row('milk',null,null,{date:'2026-12-19',label:'useBy'})],[],null,{entities:[]});
f('expiry-09',[],[],[],[],{entities:[],reminder:'2026-12-12T09:00:00-08:00'});
f('variant-03',[],[row('peanut butter')],[row('almond butter')],null,{entities:['almond butter']});
f('variant-09',[],[],[row('diapers',null,null,{size:'4'})],[],{entities:['diapers']});
f('multi-03',[row('milk')],[],[row('milk',null,null,{status:'purchased'}),row('bananas')],[row('milk',null,null,{stock:'present'})],{entities:['milk','bananas']});
f('multi-09',[],[row('spinach')],[row('spinach')],[row('spinach',0,null,{stock:'out',status:'discarded'})],{entities:['spinach']});
f('edge-03',[],[],[],[],{entities:[]});
f('edge-09',[],[],[],[],{entities:[],response:['order']});
f('family-03',[],[],[row('paper towels')],[],{entities:['paper towels'],listID:'family',otherPrivate:true,expectedDestination:'family'});
f('family-09',[row('eggs')],[row('eggs',null,null,{stock:'low',confirmedAt:'2026-12-09T12:00:00Z'})],null,null,{entities:[],response:['eggs','already']});
module.exports={fixtures,now};
