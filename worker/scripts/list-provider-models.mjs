// Server-only authenticated model discovery, not a semantic benchmark or model recommendation.
const required=['GEMINI_API_KEY','OPENAI_API_KEY'];const missing=required.filter(k=>!process.env[k]);
if(missing.length){console.log(JSON.stringify({status:'BLOCKED',missing,semanticAPICalls:0}));process.exit(2);}
for(const provider of ['gemini','openai']){
 const url=provider==='gemini'?'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000':'https://api.openai.com/v1/models';
 const headers=provider==='gemini'?{'x-goog-api-key':process.env.GEMINI_API_KEY}:{Authorization:'Bearer '+process.env.OPENAI_API_KEY};
 const r=await fetch(url,{headers,redirect:'error',signal:AbortSignal.timeout(15000)});if(!r.ok)throw Error(provider+' model discovery HTTP '+r.status);
 const body=await r.json();const models=provider==='gemini'?body.models?.map(x=>({id:x.name,capabilities:x.supportedGenerationMethods})):body.data?.map(x=>({id:x.id}));
 console.log(JSON.stringify({provider,models,hasMore:!!body.nextPageToken,note:'Availability metadata is not Structured Output compatibility, pricing, quality or a selected winner.'},null,2));
}
