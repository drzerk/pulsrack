// Stereo PCM tap, downstream of the insert chain. Transfer in chunks, not per sample.
class Capture extends AudioWorkletProcessor{
 constructor(){
  super()
  this.reset()
  this.port.onmessage=({data})=>{
   if(data==="start"){this.reset();this.recording=true}
   if(data==="stop"){
    this.recording=false
    this.flush()
    this.port.postMessage("end")
   }
  }
 }
 reset(){this.buf=new Int16Array(8192);this.n=0}
 flush(){
  if(!this.n)return
  const block=this.buf.slice(0,this.n)
  this.port.postMessage(block,[block.buffer])
  this.n=0
 }
 process([input],[out]){
  if(!input.length)return true
  for(let i=0;i<out[0].length;i++){
   for(let c=0;c<2;c++){
    const v=Math.max(-1,Math.min(1,input[c%input.length][i]||0))
    out[c][i]=v
    if(this.recording)this.buf[this.n++]=Math.round(v*32767)
   }
   if(this.n===this.buf.length)this.flush()
  }
  return true
 }
}
registerProcessor("capture",Capture)

// Local plug-ins export process(sample,amount,sampleRate) -> sample. Independent channel state.
class Insert extends AudioWorkletProcessor{
 constructor({processorOptions:{module,amount}}){
  super()
  this.fx=[0,1].map(()=>new WebAssembly.Instance(module).exports.process)
  this.amount=amount
  this.port.onmessage=e=>this.amount=e.data
 }
 process([input],[out]){
  if(!input.length)return true
  for(let c=0;c<2;c++){
   const src=input[c%input.length]
   for(let i=0;i<src.length;i++){
    const v=this.fx[c](src[i],this.amount,sampleRate)
    out[c][i]=Number.isFinite(v)?Math.max(-1,Math.min(1,v)):0
   }
  }
  return true
 }
}
registerProcessor("insert",Insert)
