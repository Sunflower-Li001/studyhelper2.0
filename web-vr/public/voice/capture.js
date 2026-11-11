class VoiceCapture extends AudioWorkletProcessor {
  constructor(){super();this.buffer=new Float32Array(4096);this.offset=0;}
  process(inputs){
    const data=inputs[0]?.[0];
    if(data)for(let i=0;i<data.length;i++){
      this.buffer[this.offset++]=data[i];
      if(this.offset===this.buffer.length){this.port.postMessage(this.buffer,[this.buffer.buffer]);this.buffer=new Float32Array(4096);this.offset=0;}
    }
    return true;
  }
}
registerProcessor('voice-capture',VoiceCapture);
