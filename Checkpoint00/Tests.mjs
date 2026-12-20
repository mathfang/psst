import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Script} from 'node:vm';
import {hasLaterReply,checkMail} from './Mail.mjs';
import {exchange,handler} from './Voice.mjs';

const inbox=[{conversationId:'a',receivedDateTime:'2026-02-01T11:00:00Z'}];
const sent=[{conversationId:'a',sentDateTime:'2026-02-01T12:00:00Z'}];
const client='12345678-abcd-abcd-abcd-123456789012';
const device={device_code:'fixture',user_code:'test',expires_in:600};
const sdp='v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n';
test('pair by conversation and chronology',()=>{
  assert.ok(hasLaterReply(inbox,sent));
  for(const item of [{conversationId:'b'}, {sentDateTime:'2026-01-01'}, {sentDateTime:null}]){
    assert.equal(hasLaterReply(inbox,[{...sent[0],...item}]),false);
  }
});
test('device consent, backoff and two metadata-only Graph reads',async()=>{
  const delays=[],urls=[];
  const replies=[device,{error:'authorization_pending'},{error:'slow_down'},{access_token:'mock'},{value:inbox},{value:sent}];
  const matched=await checkMail(client,async(url,opts)=>{
    urls.push(url);
    if(url.includes('devicecode'))assert.equal(opts.body.get('scope'),'https://graph.microsoft.com/Mail.ReadBasic');
    if(url.includes('/me/')){
      assert.equal(opts.headers.Authorization,'Bearer mock');
      assert.match(new URL(url).searchParams.get('$select'),/^conversationId,(received|sent)DateTime$/);
    }
    const json=replies.shift();
    return Response.json(json,{status:json.error?400:200});
  },async ms=>delays.push(ms),()=>{});
  assert.equal(matched,true);assert.deepEqual(delays,[5000,5000,10000]);
  assert.match(urls[4],/inbox/);assert.match(urls[5],/sentitems/);
});
test('denied authorization stops before any graph read',async()=>{
  await assert.rejects(checkMail(client,async url=>{
    assert.match(url,/login.microsoftonline.com/);
    return url.endsWith('devicecode')?Response.json(device):Response.json({error:'access_denied'},{status:400});
  },async()=>{},()=>{}),/authorization failed/);
});
test('live uses audio only and returns SDP without secrets',async()=>{
  assert.equal(await exchange(sdp,'test',async(url,opts)=>{
    assert.equal(url,'https://api.openai.com/v1/live/sessions');
    assert.equal(opts.headers.Authorization,'Bearer test');
    const {session,transport}=JSON.parse(opts.body);
    assert.equal(session.model,'gpt-live-1.2');
    assert.deepEqual(transport,{type:'webrtc',sdp});
    return Response.json({transport:{sdp:'answer'}},{status:201});
  }),'answer');
  await assert.rejects(exchange(sdp+'m=video 9','test'),/audio SDP/);
  await assert.rejects(exchange(sdp,''),/Missing/);
});
test('origin, one-session limit and upstream failure',async()=>{
  let requests=0;
  const handle=handler('fixture',async()=>{requests++;return new Response('private',{status:403})});
  const call=async origin=>{
    const req={method:'POST',url:'/session',headers:{host:'127.0.0.1:47631',origin,'content-type':'application/sdp'},async *[Symbol.asyncIterator](){yield sdp}};
    let status;
    await handle(req,{writeHead(n){status=n},end(text){assert.doesNotMatch(text,/private/)}});
    return status;
  };
  assert.equal(await call('https://example.org'),403);
  assert.equal(await call('http://127.0.0.1:47631'),502);
  assert.equal(await call('http://127.0.0.1:47631'),409);
  assert.equal(requests,1);
});
const browser = new Script(readFileSync(new URL('Voice.html',import.meta.url),'utf8').split('<script>')[1].split('</script>')[0]);
test('browser test script parses',()=>assert.ok(browser));
test('local tones attach their MediaStreams and mute only the input',async()=>{
  const controls = new Map();
  const document = {getElementById(id){
    if(!controls.has(id)) controls.set(id,{});
    return controls.get(id);
  }};
  const streams = [], attached = [];
  class AudioContext {
    resume() {}
    close() {}
    createOscillator(){return {frequency:{},connect(){},start(){}}}
    createMediaStreamDestination(){
      const track={enabled:true};
      const stream={getAudioTracks:()=>[track]};
      streams.push(stream);
      return {stream};
    }
  }
  class RTCPeerConnection {
    iceGatheringState='complete';
    energy=0;
    addTrack(track,stream){
      if(!streams.includes(stream)) throw TypeError('Expected a MediaStream');
      assert.equal(stream.getAudioTracks()[0],track);
      this.index=attached.push(stream)-1;
    }
    createOffer(){return {}}
    createAnswer(){return {}}
    setLocalDescription(d){this.localDescription=d}
    setRemoteDescription(){}
    getStats(){
      const remote=attached[1-this.index].getAudioTracks()[0];
      if(remote.enabled)this.energy+=1;
      return [{type:'inbound-rtp',kind:'audio',totalAudioEnergy:this.energy}];
    }
    close(){}
  }
  browser.runInNewContext({document,window:{addEventListener(){}},AudioContext,RTCPeerConnection,
    setTimeout(fn,ms){if(ms<1000)fn()},clearTimeout(){}});
  await controls.get('local').onclick();
  assert.match(controls.get('status').textContent,/^PASS/);
  assert.equal(attached.length,2);
  assert.deepEqual(attached,streams);
  assert.deepEqual(attached.map(s=>s.getAudioTracks()[0].enabled),[false,true]);
});
