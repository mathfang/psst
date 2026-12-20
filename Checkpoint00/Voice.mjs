// Loopback test server. No key in client JS, URLs or logs.
import {createServer} from 'node:http';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
const host='127.0.0.1:47631';
const page=readFileSync(new URL('Voice.html',import.meta.url));
export async function exchange(sdp,key,request=fetch) {
  if(!key) throw Error('Missing server key');
  if(!sdp.startsWith('v=0') || !sdp.includes('m=audio ') || sdp.includes('m=video ')) throw Error('Expected audio SDP');
  const body={
    session:{
      model:'gpt-live-1.2',
      instructions:'This is an audio test. Start by asking slowly whether to offer Monday or Wednesday to a fictional friend. Accept interruptions and repeat the latest day. Never take any action.'
    },transport:{type:'webrtc',sdp}
  };
  const res=await request('https://api.openai.com/v1/live/sessions',{
    method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},
    body:JSON.stringify(body),signal:AbortSignal.timeout(15000)
  });
  if(!res.ok) throw Error('Live HTTP '+res.status);
  const answer=(await res.json()).transport?.sdp;
  if(!answer) throw Error('Missing answer');
  return answer;
}

export function handler(key,request=fetch) {
  let used=false;
  return async (req,res)=>{
    function reply(code,text,type='text/plain') {
      res.writeHead(code,{'Content-Type':type+'; charset=utf-8','Cache-Control':'no-store','X-Frame-Options':'DENY'});res.end(text);
    }
    if(req.headers.host!==host) return reply(403,'Wrong host');
    if(req.method==='GET' && req.url==='/') return reply(200,page,'text/html');
    if(req.method!=='POST'||req.url!=='/session'||req.headers.origin!=='http://'+host||req.headers['content-type']!=='application/sdp')return reply(403,'Blocked');
    if(!key) return reply(503,'Missing OPENAI_API_KEY on server.');
    if(used) return reply(409,'Restart the server to authorize another paid call.');
    try {
      let sdp='';
      for await (const chunk of req) {sdp+=chunk;if(sdp.length>65536)return reply(413,'Too large')}
      if(used)return reply(409,'Already started');
      used=true;
      reply(200,await exchange(sdp,key,request),'application/sdp');
    } catch(e) {reply(502,/^Live HTTP \d+$/.test(e.message)?e.message:'Session failed. Check connectivity and restart.')}
  };
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  createServer(handler(process.env.OPENAI_API_KEY)).listen(47631,'127.0.0.1',()=>console.log('Open http://'+host+'/'));
}
