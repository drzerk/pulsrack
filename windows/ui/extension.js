let proposal=null,kind="0",slot="1",busy=false;
async function askCloud(){
 $("applyProposal").hidden=true;
 $("cloudAsk").disabled=true;
 $("proposal").textContent="Anfrage läuft …";
 const key=$("cloudKey").value.trim();
 $("cloudKey").value="";
 try{
 proposal=await api("/api/cloud",{key,model:$("cloudModel").value.trim(),prompt:$("aiInput").value.trim()});
 $("proposal").textContent=proposal?`${proposal.advice}\n${proposal.bpm} BPM · Spur ${proposal.track} · ${proposal.pulses}/${proposal.steps}`:"Kein Vorschlag";
 $("applyProposal").hidden=!proposal
 }catch{$("proposal").textContent="Verbindung unterbrochen"}
 finally{$("cloudAsk").disabled=false}
}
function applyCloud(){
 if(!proposal)return;
 const args={};
 for(const k of ["bpm","track","steps","pulses"])args[k]=String(proposal[k]);
 $("applyProposal").hidden=true;
 return act("pattern generate",args)
}
async function transfer(cmd,restore=""){
 if(busy)return;
 await queue;
 if(busy||currentPage!=="device")return;
 if(cmd==="device send"){
 const target=["Kit","Sound T"+app.state.selectedTrack,"Pattern"][Number(kind)];
 if(!confirm(`${target} im Arbeitsspeicher des gewählten Rytm ${restore?"aus "+restore+" wiederherstellen":"ändern"}? Der bisherige Stand wird gesichert.`))return;
 }
 busy=true;
 document.body.inert=true;
 $("statusBar").textContent="Rytm · Übertragung läuft …";
 try{
 const result=await act(cmd,{kind,confirm:"working",restore});
 if(!result)await api("/api/state");else if(result.state.statusMessage.startsWith("Unbestätigt"))alert(result.state.statusMessage)
 }finally{busy=false;document.body.inert=false}
}
async function readFile(file){
 if(!file)return;
 if(file.size>8*1024*1024){alert("Maximal 8 MiB");return}
 const options={kind,slot};
 const reader=new FileReader();
 reader.onload=()=>act("device import",{...options,data:reader.result.split(",")[1]});
 reader.readAsDataURL(file)
}
function download(blob,name){
 const link=document.createElement("a");
 link.href=URL.createObjectURL(blob);link.download=name;link.click();
 setTimeout(()=>URL.revokeObjectURL(link.href),30000)
}
async function dumpFile(source){
 const data=await api("/api/frame?source="+source);
 if(data)download(new Blob([Uint8Array.from(atob(data.data),x=>x.charCodeAt(0))]),"Pulsrack-"+source+".syx")
}
function renderDevice(ws,s){
 const ready=app.seen&&Number(kind)===app.deviceKind&&(kind!=="1"||app.deviceTrack===s.selectedTrack-1);
 const canSend=ready&&!s.readOnly;
 const history=(s.sendHistory||[]).slice().reverse();
 ws.innerHTML=`<div class="card"><h3>Analog Rytm · Arbeitsspeicher</h3>
 <div class="tools">Eingang <select aria-label="MIDI In" onchange="act('midi config',{inPort:this.value})"><option value="-1">Keiner</option>
 ${(app.midiInputs||[]).map(p=>`<option value="${p.id}" ${s.midiInPort===p.id?"selected":""}>${esc(p.name)}</option>`).join("")}</select>
 <select aria-label="Objekt" onchange="kind=this.value;render()">${["Kit","Sound · T"+s.selectedTrack,"Pattern"].map((x,i)=>`<option value="${i}" ${i===Number(kind)?"selected":""}>${x}</option>`).join("")}</select>
 ${button("Vom Rytm holen","transfer('device read')")}
 ${ready?button("Gerätevorlage exportieren","dumpFile('device')"):""}
 ${canSend?button("Änderungen senden","transfer('device send')",true):""}</div>
 <p style="font-size:13px;line-height:1.6">${!ready?"Passenden Ausgang oben wählen. Erst holen, dann lokal bearbeiten.":s.readOnly?"Vorlage geladen. Zum Senden erst nach der Bearbeitung entsperren.":"Schreiben aktiv. Pegel und einzelne Regler gehen sofort ans Gerät."}
 <br>Kit und Sound übertragen Filter ATK, SUS, DEC, REL, FRQ, RES und Amp ATK, HLD, DEC, OVR, DEL, REV, VOL. Kit zusätzlich Spurpegel. Gesperrte Spuren bleiben erhalten. Maschinen, Synthese und weitere Seiten bleiben in der Vorlage unverändert.
 <br>Pattern übertragen Schritte, Akzent, Ton, Velocity, Microtiming, unterstützte Bedingungen, Spurlängen, Tempo und Swing. Bestehende Geräte-Locks bleiben erhalten. Lokale Locks gelten für die Vorschau.</p></div>
 <div class="card"><h3>SysEx-Datei · gewählter Objekttyp</h3><div class="tools">Platz in Projektdump <input aria-label="Platz" type="number" min="1" max="128" value="${slot}" onchange="slot=this.value">
 <input aria-label="SysEx laden" type="file" accept=".syx" onchange="readFile(this.files[0]);this.value=''">
 ${app.imported?button("Dateivorlage exportieren","dumpFile('file')"):""}</div>Einzeldump oder Projekt bis 8 MiB. Export übernimmt nur die oben genannten Änderungen in die zuletzt geladene Vorlage.</div>
 <div class="card"><h3>Übertragungen · Sicherungen</h3>${history.map((h,i)=>`<div class="tools">${esc(h.timestamp)} · ${esc(h.object)} · ${esc(h.outcome)}
 ${canSend&&h.object===["Kit","Sound","Pattern"][Number(kind)]?button("Gerätestand zurückholen",`transfer('device send',app.state.sendHistory[${history.length-i-1}].backupFile)`):""}</div>`).join("")||"Noch keine Übertragungen"}</div>`
}

let session=null,opening=false,devices=[],inputId="",take=null,takeURL="",audioMessage="",finishing=false;
const rack=[];
const plugins={
 "Hochpass":{init:10,node:c=>{const f=c.createBiquadFilter();f.type="highpass";return f},set:(f,v)=>f.frequency.value=20*100**v},
 "Tiefpass":{init:90,node:c=>c.createBiquadFilter(),set:(f,v)=>f.frequency.value=150*130**v},
 "Kompressor":{init:42,node:c=>c.createDynamicsCompressor(),set:(f,v)=>f.threshold.value=-60*v},
 "Gain":{init:50,node:c=>c.createGain(),set:(f,v)=>f.gain.value=2*v},
 "Sättigung":{init:25,node:c=>c.createWaveShaper(),set:(f,v)=>{f.curve=Float32Array.from({length:2049},(_,i)=>Math.tanh((1+v*5)*(i/1024-1)))}}
};
function setAmount(i,value){
 const item=rack[i];item.amount=Number(value)
 if(!item.node)return
 if(item.module)item.node.port.postMessage(item.amount/100)
 else plugins[item.name].set(item.node,item.amount/100)
}
function chain(){
 if(!session)return;
 const {ctx,source,tap,nodes}=session;
 source.disconnect();
 nodes.forEach(x=>x.disconnect());nodes.length=0;
 let prev=source;
 rack.forEach((item,i)=>{
 if(item.off)return;
 if(!item.node){
 item.node=item.module?new AudioWorkletNode(ctx,"insert",{outputChannelCount:[2],processorOptions:{module:item.module,amount:item.amount/100}}):plugins[item.name].node(ctx);
 item.node.onprocessorerror=()=>{item.off=true;audioMessage="Plugin gestoppt · Bypass aktiv";refreshRack()}
 }
 setAmount(i,item.amount);
 prev.connect(item.node);prev=item.node;nodes.push(prev)
 });
 prev.connect(tap)
}
function refreshRack(){chain();if(currentPage==="audio")renderAudio($("workspace"))}
function addFX(name,module=null){
 if(rack.length>=8){alert("Maximal acht Inserts");return}
 rack.push({name,module,amount:module?50:plugins[name].init,off:false});
 refreshRack()
}
async function loadPlugin(file){
 if(!file)return
 try{
 if(file.size>2**20)throw Error("Plugin größer als 1 MiB")
 const mod=await WebAssembly.compile(await file.arrayBuffer());
 if(WebAssembly.Module.imports(mod).length||!WebAssembly.Module.exports(mod).some(x=>x.kind==="function"&&x.name==="process"))throw Error("Erwartet process ohne externe Importe")
 addFX(file.name,mod)
 }catch(e){alert(e.message)}
}
function swapFX(i,j){[rack[i],rack[j]]=[rack[j],rack[i]];refreshRack()}
function wav(parts,bytes,rate){
 const h=new DataView(new ArrayBuffer(44))
 function tag(pos,s){for(let i=0;i<s.length;i++)h.setUint8(pos+i,s.charCodeAt(i))}
 tag(0,"RIFF");tag(8,"WAVEfmt ");tag(36,"data");
 for(const [p,v] of [[4,36+bytes],[16,16],[24,rate],[28,rate*4],[40,bytes]])h.setUint32(p,v,true)
 for(const [p,v] of [[20,1],[22,2],[32,4],[34,16]])h.setUint16(p,v,true)
 return new Blob([h,...parts],{type:"audio/wav"})
}
async function startInput(){
 if(opening||session||finishing)return;
 opening=true;audioMessage="Eingang wird geöffnet …";renderAudio($("workspace"))
 let ctx,stream;
 try{
 ctx=new AudioContext({latencyHint:"interactive"});
 await ctx.resume();
 await ctx.audioWorklet.addModule("/processor.js")
 stream=await navigator.mediaDevices.getUserMedia({audio:{deviceId:inputId?{exact:inputId}:undefined,channelCount:{ideal:2},echoCancellation:false,noiseSuppression:false,autoGainControl:false}})
 devices=(await navigator.mediaDevices.enumerateDevices()).filter(d=>d.kind==="audioinput")
 if(currentPage!=="audio")throw Error("Seite verlassen")
 inputId=stream.getAudioTracks()[0].getSettings().deviceId||"";
 const tap=new AudioWorkletNode(ctx,"capture",{outputChannelCount:[2]}),meter=ctx.createAnalyser(),monitor=ctx.createGain();
 monitor.gain.value=0;
 tap.connect(meter).connect(monitor).connect(ctx.destination)
 const s=session={ctx,stream,source:ctx.createMediaStreamSource(stream),tap,meter,monitor,nodes:[],bytes:0,parts:[],recording:false};
 tap.port.onmessage=e=>{
 if(e.data==="end"){finishTake(s);return}
 s.parts.push(e.data);s.bytes+=e.data.byteLength;
 if(s.bytes>=256*1024*1024&&s.recording)stopTake()
 }
 stream.getAudioTracks()[0].onended=()=>{if(session===s)endAudio()}
 chain()
 const buf=new Float32Array(meter.fftSize)
 s.timer=setInterval(()=>{
 if(!$("meter"))return
 meter.getFloatTimeDomainData(buf);
 let peak=0;for(const x of buf)peak=Math.max(peak,Math.abs(x))
 $("meter").value=peak
 $("elapsed").textContent=(s.bytes/ctx.sampleRate/4).toFixed(1)+" s"
 },80)
 audioMessage=stream.getAudioTracks()[0].label+" · "+ctx.sampleRate+" Hz"
 }catch(e){
 stream?.getTracks().forEach(x=>x.stop());ctx?.close();session=null;
 audioMessage="Eingang nicht verfügbar · "+e.message
 }finally{opening=false;if(currentPage==="audio")renderAudio($("workspace"))}
}
function startTake(){
 if(!session||session.recording||finishing)return;
 if(take&&!confirm("Letzte Aufnahme ersetzen? Vorher als WAV sichern."))return;
 session.bytes=0;session.parts=[];session.recording=true;
 session.tap.port.postMessage("start");renderAudio($("workspace"))
}
function stopTake(){
 if(!session?.recording)return;
 session.recording=false;finishing=true;
 session.tap.port.postMessage("stop")
 session.timeout=setTimeout(()=>{if(finishing&&session){finishTake(session);endAudio()}},2000)
}
function finishTake(s){
 clearTimeout(s.timeout);
 if(s.bytes){
 take=wav(s.parts,s.bytes,s.ctx.sampleRate);s.parts=[];
 if(takeURL)URL.revokeObjectURL(takeURL)
 takeURL=URL.createObjectURL(take);
 }
 finishing=false;
 if(s.closing)endAudio();
 if(currentPage==="audio")renderAudio($("workspace"))
}
function endAudio(){
 const s=session;if(!s)return;
 s.monitor.gain.value=0;
 s.stream.getTracks().forEach(x=>x.stop());
 if(s.recording||finishing){s.closing=true;stopTake();return}
 clearInterval(s.timer);s.ctx.close();session=null;
 rack.forEach(x=>x.node=null);audioMessage="Eingang geschlossen"
 if(currentPage==="audio")renderAudio($("workspace"))
}
window.addEventListener("beforeunload",e=>{if(session?.recording||finishing){e.preventDefault();e.returnValue=""}})
function renderAudio(ws){
 const s=session;
 ws.innerHTML=`<div class="card"><h3>Audioeingang · Stereo</h3>
 <div class="tools"><select aria-label="Audioeingang" ${s||opening?"disabled":""} onchange="inputId=this.value">
 <option value="">Standardgerät</option>${devices.map(d=>`<option value="${esc(d.deviceId)}" ${inputId===d.deviceId?"selected":""}>${esc(d.label)}</option>`).join("")}</select>
 ${s?button("Eingang schließen","endAudio()"):button("Eingang öffnen","startInput()")}
 ${s?button("Monitoring","session.monitor.gain.value=session.monitor.gain.value?0:0.35;renderAudio($('workspace'))",!!s.monitor.gain.value):""}
 <meter id="meter" min="0" max="1" high="0.94" optimum="0.5"></meter> ${esc(audioMessage)}</div>
 <small>Nach der ersten Freigabe den Eingang schließen, um das Gerät zu wechseln. Monitoring mit Kopfhörern nutzen. Seitenwechsel beendet den Eingang.</small></div>
 <div class="card"><h3>Plugin-Rack · ${rack.length} / 8</h3><div class="tools">
 ${Object.keys(plugins).map(name=>button("+ "+name,`addFX('${name}')`)).join("")}
 <label class="pill">+ WASM-Plugin<input hidden type="file" accept=".wasm" onchange="loadPlugin(this.files[0])"></label></div>
 ${rack.map((item,i)=>`<div class="tools"><b>${i+1} · ${esc(item.name)}</b>
 <input aria-label="Effekt ${i+1}" type="range" min="0" max="100" value="${item.amount}" oninput="setAmount(${i},this.value);this.nextElementSibling.textContent=this.value"><span>${item.amount}</span>
 ${button("Bypass",`rack[${i}].off=!rack[${i}].off;refreshRack()`,item.off)}
 ${i?button("↑",`swapFX(${i},${i-1})`):""}
 ${i+1<rack.length?button("↓",`swapFX(${i},${i+1})`):""}
 ${button("Entfernen",`rack.splice(${i},1);refreshRack()`)}</div>`).join("")}
 <small>Nur vertrauenswürdige WASM-Plugins im Pulsrack-Format laden. Effekte gelten für Monitoring und Aufnahme dieser Sitzung.</small></div>
 <div class="card"><h3>Aufnahme · nach Effekten</h3><div class="tools">
 ${s&&!finishing?(s.recording?button("■ Stopp","stopTake()",true):button("● Aufnahme","startTake()")):""}
 <span id="elapsed"></span>${take?`<audio controls src="${takeURL}"></audio>${button("WAV speichern","download(take,'Pulsrack-'+Date.now()+'.wav')")}`:""}
 </div><small>16-Bit-PCM · automatischer Stopp bei 256 MiB. Vor dem Schließen als WAV speichern.</small></div>`
}
