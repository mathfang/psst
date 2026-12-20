// Personal pilot only. No token cache, mailbox writes, or message-body retrieval.
import {setTimeout as sleep} from 'node:timers/promises';
import {pathToFileURL} from 'node:url';

export function hasLaterReply(inbox, sent) {
  const first = new Map();
  for (const {conversationId:id, receivedDateTime:when} of inbox) {
    if (id && Number.isFinite(Date.parse(when))) first.set(id, Math.min(first.get(id) ?? Infinity, Date.parse(when)));
  }
  return sent.some(m => first.has(m.conversationId) && Date.parse(m.sentDateTime)>first.get(m.conversationId));
}

export async function checkMail(clientID, request=fetch, wait=sleep, report=console.log) {
  if (!clientID || !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(clientID)) throw Error('Set MS_CLIENT_ID to your public Entra application ID.');
  const oauth = async (endpoint, params) => {
    const res=await request('https://login.microsoftonline.com/organizations/oauth2/v2.0/'+endpoint,{
      method:'POST',body:new URLSearchParams({client_id:clientID,...params}),signal:AbortSignal.timeout(15000)
    });
    const data=await res.json();
    if (!res.ok && !['authorization_pending','slow_down'].includes(data.error)) throw Error('Microsoft authorization failed (HTTP '+res.status+'). Check consent and tenant policy.');
    return data;
  };
  const device=await oauth('devicecode',{scope:'https://graph.microsoft.com/Mail.ReadBasic'});
  if(!device.device_code || !device.user_code) throw Error('Device login unavailable.');
  report('Sign in at https://microsoft.com/devicelogin using the code shown only here: '+device.user_code);
  let interval=Math.max(5,device.interval||5);
  const expiry=Date.now()+device.expires_in*1000;
  while(Date.now()<expiry) {
    await wait(interval*1000);
    const result=await oauth('token',{grant_type:'urn:ietf:params:oauth:grant-type:device_code',device_code:device.device_code});
    if(result.error==='slow_down') interval+=5;
    if(!result.access_token) continue;
    async function recent(folder,field) {
      const query=new URLSearchParams({'$select':'conversationId,'+field,'$orderby':field+' desc','$top':'100'});
      const res=await request('https://graph.microsoft.com/v1.0/me/mailFolders/'+folder+'/messages?'+query,{
        headers:{Authorization:'Bearer '+result.access_token},signal:AbortSignal.timeout(15000)
      });
      if(!res.ok) throw Error('Graph '+folder+' unavailable (HTTP '+res.status+').');
      const data=await res.json();
      if (!Array.isArray(data.value)) throw Error('Unexpected mail response.');
      return data.value;
    }
    const inbox=await recent('inbox','receivedDateTime'), sent=await recent('sentitems','sentDateTime');
    return hasLaterReply(inbox,sent);
  }
  throw Error('Login expired.');
}

if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  try {
    const found=await checkMail(process.env.MS_CLIENT_ID);
    console.log(found?'PASS: found an inbox conversation with a later sent item.':'INCONCLUSIVE: both folders read, no paired conversation in the latest 100 of each.');
    if(!found) process.exitCode=2;
  } catch(e) {console.error(e.message);process.exitCode=1}
}
