const $=id=>document.getElementById(id);
const range=n=>Array.from({length:n},(_,i)=>i);
const button=(text,action,active=false)=>`<button class="pill ${active?'active':''}" onclick="${action}">${text}</button>`;
let bank=0, step=0, track=0, from=1,to=2,morph=0;
function snapshotControls(s){
 const select=(key,num)=>`<select aria-label="${key}" onchange="${key}=Number(this.value)">${s.snapshots.map((x,i)=>`<option value="${i+1}" ${num===i+1?'selected':''}>K${i+1}${x?' •':''}</option>`).join("")}</select>`;
 return `${select("from",from)} ↔ ${select("to",to)}
 <input aria-label="Morph" type="range" min="0" max="100" value="${morph}" onchange="morph=this.value;act('snapshots morph',{'slot-a':String(from),'slot-b':String(to),percent:this.value})">
 ${button("Links sichern","act('snapshots capture',{slot:String(from)})")}
 ${button("Rechts sichern","act('snapshots capture',{slot:String(to)})")}`
}
function renderLibrary(ws,s){
 ws.innerHTML=`<div class="card"><h3>Kit-Bibliothek</h3><div class="tools">
 <input id="title" type="text" maxlength="60" value="${esc(s.liveKit.name)}">
 ${button("Kopie sichern","act('library save',{title:$('title').value})")}
 ${button("Neues Kit","act('kits new',{title:$('title').value})")}</div>
 ${(s.kitsLibrary||[]).map((k,i)=>`<div class="tools">${button("Laden",`act('library load',{index:'${i}'})`)} ${esc(k.name)}</div>`).join("")}</div>`
}
function renderProjects(ws,s){
 const list=side=>s['project'+side].slice(bank*16,bank*16+16).map((slot,n)=>{
 const i=bank*16+n, other=side==='A'?'B':'A';
 const save=`act('project save',{side:'${side}',index:'${i}'})`;
 const copy=`act('project transfer',{direction:'${side}2${other}',sourceSlot:'${i}',targetSlot:'${i}'})`;
 const guard=used=>used?"confirm('Belegten Platz überschreiben?') && ":"";
 return `<div class="tools"><b>${esc(slot.code)}</b> ${slot.filled?esc(slot.kitName)+' · '+esc(slot.a4Name):'Leer'}<span class="spacer"></span>
 ${slot.filled?button("Laden",`act('project load',{side:'${side}',index:'${i}'})`)+button("→ "+other,guard(s['project'+other][i].filled)+copy):''}
 ${button("Sichern",guard(slot.filled)+save)}</div>`
 }).join("");
 ws.innerHTML=`<div class="tools">Bank ${range(8).map(i=>button("ABCDEFGH"[i],`bank=${i};render()`,bank===i)).join("")}</div>
 <div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(410px,1fr));gap:14px">${["A","B"].map(side=>`<div class="card"><h3>Projekt ${side}</h3>${list(side)}</div>`).join("")}</div>`
}
function editStep(key,value){
 return act("pattern edit",{index:String(track),step:String(step),key,value:String(value)})
}
function renderPattern(ws,s){
 const pat=s.livePattern,t=pat.tracks[track],st=t.steps[step],start=16*Math.floor(step/16);
 const number=(label,k,v,min,max)=>`<label>${label} <input type="number" min="${min}" max="${max}" value="${v}" onchange="editStep('${k}',this.value)"></label>`;
 const rows=s.liveKit.tracks.map((voice,i)=>`<div class="step-row">
 ${button((i+1)+" "+esc(voice.role),`track=${i};render()`,i===track)}
 ${range(16).map(j=>{
 const k=start+j,x=pat.tracks[i].steps[k];
 return `<button aria-pressed="${x.enabled}" class="step-led ${x.enabled?'on':''} ${k===step&&track===i?'sel':''} ${k>=pat.tracks[i].length?'outside':''}" onclick="track=${i};step=${k};if(event.shiftKey)render();else act('pattern toggle',{track:'${i+1}',step:'${k+1}'})">${k+1}${x.accent?'!':''}${x.volume!=null||x.cutoff!=null?'•':''}</button>`
 }).join("")}</div>`).join("");
 ws.innerHTML=`<div class="card"><h3>Pattern · Shift + Klick wählt ohne Umschalten</h3>
 <div class="tools">${range(4).map(i=>button((1+i*16)+"–"+(16+i*16),`step=${16*i};render()`,start===16*i)).join("")}
 ${number("Spurlänge","length",t.length,1,64)} ${number("Swing %","swing",pat.swing,50,80)}
 ${button(audioCtx?"Stopp":"▶ Rhythmus hören","preview()",!!audioCtx)} <small>Lokale Vorschau · graue Schritte außerhalb der Spurlänge</small></div>
 ${rows}
 <div class="tools">Euklid · Spur ${track+1}
 <label>Impulse <input type="number" min="0" max="64" id="pulse" value="${t.pulses||4}"></label>
 <label>Rotation <input id="rotation" type="number" value="0"></label>
 ${button("Erzeugen",`act('pattern generate',{track:'${track+1}',pulses:$('pulse').value,steps:'${t.length}',rotate:$('rotation').value})`)}
 ${button("Humanize",`act('pattern generate',{track:'${track+1}',humanize:'true'})`)}</div>
 <h3>Spur ${track+1} · Schritt ${step+1}</h3>
 <div class="tools">${number("Velocity","velocity",st.velocity,1,127)} ${number("Ton","note",st.note,-24,24)} ${number("Micro","micro",st.micro,-23,23)}
 ${button("Akzent","editStep('accent',1)",st.accent)}
 <select aria-label="Bedingung" onchange="editStep('condition',this.value)">${["100%","25%","50%","75%","1:2","2:2","1:4"].map(c=>`<option ${c===st.condition?'selected':''}>${c}</option>`).join("")}</select>
 Locks ${number("Cutoff","cutoff",st.cutoff??-1,-1,127)} ${number("Volume","volume",st.volume??-1,-1,127)} · −1 = aus</div></div>`
}
let audioCtx=null,timer;
function stopPreview(){
 clearInterval(timer);
 if(audioCtx)audioCtx.close();
 audioCtx=null;
}
function preview(){
 if(audioCtx){stopPreview();render();return}
 const ctx=audioCtx=new AudioContext();
 let pos=0,next=ctx.currentTime+.09;
 function schedule(){
 const s=app.state,p=s.livePattern,dt=15/p.bpm;
 if(next<ctx.currentTime)next=ctx.currentTime+.09;
 while(next<ctx.currentTime+.35){
 const solo=s.liveKit.tracks.some(t=>t.soloed);
 p.tracks.forEach((lane,i)=>{
 const v=s.liveKit.tracks[i],x=lane.steps[pos%lane.length];
 if(!x.enabled||v.muted||(solo&&!v.soloed)||v.machine==="Disable")return;
 const [a,b]=x.condition.split(":").map(Number);
 if(b?Math.floor(pos/lane.length)%b!==a-1:Math.random()*100>=parseInt(x.condition))return;
 const at=Math.max(ctx.currentTime,next+dt*((pos%2)*(p.swing-50)/50+x.micro/48));
 const osc=ctx.createOscillator(),gain=ctx.createGain(),filter=ctx.createBiquadFilter();
 osc.type=i<5?"sine":"triangle";
 const hz=(i===0?56:110*Math.pow(1.34,i))*Math.pow(2,x.note/12);
 osc.frequency.setValueAtTime(hz*1.7,at);
 osc.frequency.exponentialRampToValueAtTime(hz,at+.025);
 filter.frequency.value=80*2**((x.cutoff??v.filter.FRQ??88)/17);
 gain.gain.setValueAtTime(.08*(x.accent?1.3:1)*v.level*x.velocity*(x.volume??v.amp.VOL??110)/127**3,at);
 gain.gain.exponentialRampToValueAtTime(.00001,at+.15);
 osc.connect(filter).connect(gain).connect(ctx.destination);
 osc.start(at);osc.stop(at+.16);
 });
 next+=dt;pos++;
 }
 }
 schedule();timer=setInterval(schedule,35);render();
}

const lessons=[
 ["kit","Willkommen bei Pulsrack","Hier baust du ein Drum-Kit, programmierst Rhythmen und kombinierst sie mit vier Synth-Stimmen zu einem Live-Set. Die Tour öffnet jede Ansicht direkt. Sie verändert keine Klänge und startet keine Wiedergabe.","Du kannst neben der Tour arbeiten. Eigene Änderungen speichert Pulsrack automatisch."],
 ["kit","Zuerst die MIDI-Verbindung","Oben wählst du den MIDI-Ausgang. „Nur Lesen“ ist bei jedem Programmstart aktiv. Du kannst alle lokalen Werkzeuge ohne Gerät ausprobieren.","Lass das Schloss geschlossen. Nach dem Entsperren können Pegel und ausgewählte Filter- und Amp-Regler sofort den Rytm verändern. Undo wirkt nur lokal."],
 ["kit","Ein Kit aus zwölf Spuren","Wähle ein Pad und darunter die passende Maschine. TRG steuert den Trigger, SYN die Synthese, SMP das Sample, FLT den Filter, AMP die Lautstärke und LFO die Modulation.","Mit „Sperren“ schützt du eine Spur beim Ausprobieren der Flavors. Die Zahl am Pad ist die Spurnummer."],
 ["kit","Zwei Klangstände vergleichen","Wähle links und rechts je einen der zwölf Snapshot-Plätze. Ein Punkt markiert belegte Plätze. Sichere ein Kit links, verändere es und sichere die zweite Fassung rechts.","Ziehe den Morph-Regler zwischen den beiden gespeicherten Klängen. Beim Sichern wird der gewählte Snapshot ersetzt."],
 ["mixer","Den Mix ausbalancieren","Die Fader regeln die Pegel. M schaltet eine Spur stumm, S isoliert sie in der Rhythmusvorschau. Die Master-FX-Regler bearbeiten Delay, Hall, Drive und Kompression lokal. Die drei XY-Felder verändern Filter, Drive und Effekte.","Auto-Mix nähert aktive Pegel an Richtwerte für die jeweilige Spur an. Gesperrte und stumme Spuren bleiben erhalten."],
 ["pattern","Rhythmen programmieren","Die vier Seiten zeigen je 16 Schritte. Wähle eine Spur und stelle ihre Länge bis 64 ein. Ein Klick setzt oder löscht einen Schritt. Grau bedeutet außerhalb der Schleife.","„Rhythmus hören“ spielt vereinfachte lokale Testklänge. Stelle oben das Tempo ein. Die Vorschau sendet kein MIDI."],
 ["pattern","Euklid, Timing und Locks","Verteile mit Impulsen und Rotation Schläge auf die gewählte Spur. Humanize versetzt sie leicht. Mit Shift + Klick wählst du einen Schritt aus, ohne ihn umzuschalten.","Velocity, Ton, Microtiming und Akzent gelten pro Schritt. 1:2 spielt jeden ersten von zwei Durchläufen. Cutoff und Volume überschreiben den Spurwert nur hier. −1 entfernt den Lock."],
 ["a4","Analog Four bearbeiten","Wähle ein Klangrezept als Ausgangspunkt. Pro Stimme kannst du Filter, Hüllkurve und Effekte anpassen. Die Four-Einstellungen bleiben im aktiven Projekt.","Sichere die Kombination unter A↔B. Dieser Editor überträgt keine Sounds an den Four und die Rhythmusvorschau spielt nur die Drum-Spuren."],
 ["projects","Zwei Projekte organisieren","Beide Projekte haben acht Bänke mit je 16 Plätzen. „Sichern“ speichert Rytm-Kit, Pattern und Four-Kit zusammen. „Laden“ übernimmt alle drei in den Editor.","Der Pfeil kopiert zum gleichen Platz auf der anderen Seite. Vor dem Überschreiben eines belegten Ziels fragt Pulsrack nach."],
 ["setlist","Eine Live-Show vorbereiten","Erzeuge aus dem aktuellen Material sechs oder acht Phasen. Jede Phase enthält eine eigene Kombination aus Tempo, Spuren, Pattern und Four-Stimmen.","„Teil laden“ holt die Phase in den Editor. Die Hinweise sind Spielvorschläge. Die Show läuft nicht automatisch ab."],
 ["history","Änderungen zurücknehmen","Die Pfeile oben und Strg+Z bzw. Strg+Y gehen durch bis zu 24 lokale Änderungen dieser Sitzung. Eine neue Bearbeitung ersetzt den Vorwärtsverlauf.","Beim Neustart beginnt der Verlauf leer. „Alles sichern“ speichert beide Projekte, Bibliothek, Snapshots und Setlist dauerhaft. Wähle eine Sicherung zum Wiederherstellen."],
 ["library","Kits sammeln und Projekte teilen","Unter Bibliothek speicherst du benannte Kopien des Rytm-Kits und lädst sie wieder. Pattern und Four bleiben dabei unverändert.","„Projekt exportieren“ sichert das aktive Trio als .pulsrackproj. Import lädt dieses Trio. Die Datei enthält weder ganze Bänke noch die Setlist. SysEx-Dateien lädst du im Bereich Rytm."],
 ["device","Rytm über USB","Wähle oben den Rytm-Ausgang und hier den passenden Eingang. Hole Kit, Pattern oder den Sound der gewählten Spur. Das lädt den lokalen Editor und aktiviert Nur Lesen.","Bearbeite lokal. Erst zum Senden entsperren. Pulsrack vergleicht den Gerätestand, sichert ihn und liest die Änderungen zurück. Gespeicherte Slots bleiben unberührt."],
 ["device","SysEx-Dateien","Wähle Typ und Platz der Quelldatei und lade eine .syx-Datei. Der Export basiert auf dieser Vorlage und erhält unbekannte Felder.","Lies vor dem Senden die Liste der unterstützten Felder. Bei einer Abweichung erneut holen. Das Protokoll bietet die Rückkehr zur vorherigen Gerätesicherung."],
 ["audio","Aufnahme und Plugin-Rack","Wähle nach der Freigabe den Audioeingang deines Interfaces. Der Pegel zeigt das Signal hinter der Effektkette. Monitoring bleibt zunächst aus. Nutze Kopfhörer gegen Rückkopplungen.","Ordne Effekte, aktiviere Bypass oder lade ein kompatibles WASM-Plugin. Aufnahme starten, stoppen und WAV speichern. Ein Seitenwechsel beendet die Aufnahme und gibt den Eingang frei."],
 ["kit","Offline-Co-Pilot","Der Co-Pilot rechts verwendet lokale Regeln. Er erkennt zum Beispiel „Acid“, „Dub“ und „Set“. Absenden bearbeitet das aktuelle Material direkt.","Strg+K öffnet und schließt den Co-Piloten. Optional kannst du unter Cloud Modell und API-Key angeben. Erst „Cloud-Vorschlag anfordern“ sendet die Aufgabe. Übernimm den Vorschlag nach Prüfung."],
 ["kit","Bereit für dein erstes Projekt","Mit Strg+1 bis 9 springst du zwischen den Ansichten. Strg+Umschalt+D wechselt das Design. Unten liest du den Status der letzten Aktion.","Ein guter Start ist Kit → Pattern → Mixer → A↔B → Sichern. Über „Hilfe · Tour“ kannst du jederzeit zurückkommen."]
];
function showGuide(n){
 if(n<0){$("guide").hidden=true;$("copilot").classList.remove("open");return}
 if(n>=lessons.length)n=0;
 const [page,title,body,hint]=lessons[n];
 currentPage=page;
 $("copilot").classList.toggle("open",n===lessons.length-2);
 render();$("workspace").scrollTop=0;
 const panel=$("guide");
 panel.hidden=false;
 panel.style.left=n===lessons.length-2?"120px":"auto";
 panel.style.right=n===lessons.length-2?"auto":"18px";
 panel.innerHTML=`<h3>Einführung · ${n+1} / ${lessons.length}</h3>
 <progress max="${lessons.length}" value="${n+1}"></progress>
 <h2 tabindex="-1">${title}</h2><p>${body}</p><p style="color:var(--muted)">${hint}</p>
 <div class="tools">${button("Überspringen","guide(-1)")}<div class="spacer"></div>
 ${n?button("Zurück",`guide(${n-1})`):""}
 ${n===lessons.length-1?button("Fertig","guide(-1)",true):button("Weiter",`guide(${n+1})`,true)}</div>
 <select aria-label="Kapitel" style="width:100%" onchange="guide(Number(this.value))">${lessons.map((l,i)=>`<option value="${i}" ${i===n?"selected":""}>${i+1} · ${l[1]}</option>`).join("")}</select>`;
 panel.querySelector("h2").focus({preventScroll:true});
}
async function guide(n){
 if(await act("tour",{step:String(n)}))showGuide(n);
}
window.addEventListener("keydown",e=>{
 if(e.key==="Escape"&&!$("guide").hidden){guide(-1);return}
 if(!e.ctrlKey||e.target.matches("input,textarea,select"))return;
 const k=e.key.toLowerCase();
 if(k==="z"||k==="y"){
 e.preventDefault();
 const cmd=k==="y"||e.shiftKey?"redo":"undo";
 if(app[cmd].length)act(cmd)
 }
});
