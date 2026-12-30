export const sections = ['The Wake-Up','The House Blend','Bitter Notes','Local Roast','Deep Brew','The Final Sip'];
export const emptySections = () => sections.map(heading=>({heading,body:''}));
export function initialState(){
 const edition=(date,title,stage)=>({date,title,intro:'Synthetic staging content. Replace with an editorial draft.',sections:emptySections(),closing:'Thank you for reading.',revision:1,stage,approvals:[],releases:[]});
 const a=edition('2026-12-29','The First Pour — Practice edition','draft');
 const b=edition('2026-12-28','The First Pour — Archive example','published');
 b.releases=[{revision:1,title:b.title,intro:b.intro,sections:structuredClone(b.sections),closing:b.closing,time:'2026-12-28T12:00:00Z',note:'Synthetic initial release'}];b.approvals=[1];
 return {editions:[a,b],selected:a.date,events:[{time:new Date().toISOString(),message:'Staging workspace initialized'}],sources:[]};
}
export function transition(e,action,detail={}){
 const n=structuredClone(e);
 if(action==='save'){
  if(!detail.title?.trim())throw Error('Enter an edition title.');
  if(!Array.isArray(detail.sections)||detail.sections.length!==6)throw Error('All six editorial sections are required.');
  Object.assign(n,{title:detail.title.trim(),intro:detail.intro||'',sections:structuredClone(detail.sections),closing:detail.closing||'',revision:n.revision+1,stage:'draft'});
 }else if(action==='review'){
  if(n.stage!=='draft')throw Error('Only a draft can be submitted for review.');
  n.stage='review';
 }else if(action==='approve'){
  if(n.stage!=='review')throw Error('Submit the draft for review first.');
  if(!n.approvals.includes(n.revision))n.approvals.push(n.revision);
  n.stage='approved';
 }else if(action==='reject'){
  if(n.stage!=='review'&&n.stage!=='approved')throw Error('Only an in-review or approved revision can be returned.');
  n.revision++;n.stage='draft';
 }else if(action==='publish'){
  if(n.stage!=='approved'||!n.approvals.includes(n.revision))throw Error('Approve this exact revision first.');
  if(n.releases.some(r=>r.revision===n.revision))throw Error('This revision is already released.');
  if(n.releases.length&&!detail.note?.trim())throw Error('Describe the correction before releasing a revised issue.');
  n.releases.push({revision:n.revision,title:n.title,intro:n.intro,sections:structuredClone(n.sections),closing:n.closing,time:new Date().toISOString(),note:detail.note?.trim()||'Initial test release'});
  n.stage='published';
 }else throw Error('Unknown action.');
 return n;
}
