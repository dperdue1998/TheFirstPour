// The client uses a publishable key only. The database RPC checks auth.uid(),
// verified email, founder allowlist and session ID; no administrative key is used.
export function createLiveApi({url,key,fetcher=fetch}) {
  const base=new URL(url);
  if(base.protocol!=='https:'||!key.startsWith('sb_publishable_')) throw new Error('Live configuration unavailable.');
  async function request(path,{token,body,method='POST'}={}) {
    const headers={'apikey':key,'Content-Type':'application/json'};
    if(token) headers.Authorization='Bearer '+token;
    const response=await fetcher(new URL(path,base),{method,headers,body:body===undefined?undefined:JSON.stringify(body),cache:'no-store',referrerPolicy:'no-referrer',credentials:'omit',redirect:'error',signal:AbortSignal.timeout(15000)});
    if(!response.ok){const error=new Error('Request unsuccessful');error.status=response.status;throw error}
    if(response.status===204||response.headers.get('content-length')==='0') return null;
    const raw=await response.text();return raw?JSON.parse(raw):null;
  }
  return {
    async signIn(email,password){
      const result=await request('/auth/v1/token?grant_type=password',{body:{email,password}});
      if(!result?.access_token||!Number.isFinite(result.expires_in)||result.expires_in<=0) throw new Error('Invalid session');
      return {token:result.access_token,expiresAt:Date.now()+result.expires_in*1000};
    },
    async overview(token){
      const result=await request('/rest/v1/rpc/fp_founder_overview',{token,body:{}});
      const keys=['edition_count','revision_count','release_count','source_count','enabled_source_count'];
      if(result?.mode!=='staging_read_only'||!keys.every(k=>Number.isSafeInteger(result[k])&&result[k]>=0)) throw new Error('Unexpected database response');
      return Object.fromEntries(keys.map(k=>[k,result[k]]));
    },
    async signOut(token){await request('/auth/v1/logout?scope=local',{token})}
  };
}
