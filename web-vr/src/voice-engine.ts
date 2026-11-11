import type {Model,KaldiRecognizer} from 'vosk-browser/dist/model';
import {voiceGrammar} from './voice-commands.js';

export class VoiceEngine {
  private model:Model|null=null;
  private recognizer:KaldiRecognizer|null=null;
  private context:AudioContext|null=null;
  private stream:MediaStream|null=null;
  private node:AudioWorkletNode|null=null;
  private active=false;
  private paused=false;
  private generation=0;
  private cancelLoad:(()=>void)|null=null;
  constructor(private onText:(text:string,final:boolean)=>void,private onStatus:(text:string)=>void,private onFailure:(text:string)=>void){}
  async start(){
    const token=++this.generation;
    const current=()=>this.generation===token;
    try{
      if(!window.isSecureContext||!navigator.mediaDevices?.getUserMedia||!window.AudioWorkletNode)throw new Error('请在支持麦克风和 Web Audio 的浏览器中，用 HTTPS 打开本页。');
      this.onStatus('正在请求麦克风权限…');
      // Resume within the tap handler; mobile browsers require a user gesture.
      const context=new AudioContext({sampleRate:16000});this.context=context;
      await context.resume();
      const stream=await navigator.mediaDevices.getUserMedia({video:false,audio:{channelCount:1,echoCancellation:true,noiseSuppression:true,autoGainControl:true}});
      if(!current()){stream.getTracks().forEach(t=>t.stop());return;}
      this.stream=stream;
      this.onStatus('正在加载中文模型，首次约42MB，请稍候…');
      const {Model}=await import('vosk-browser');
      if(!current())return;
      const model=new Model(new URL('/voice/vosk-small-cn-0.22.tar.gz',location.href).href,-1);this.model=model;
      await new Promise<void>((resolve,reject)=>{
        const timer=setTimeout(()=>reject(new Error('中文模型加载超时，请检查网络后重新开启。')),180000);
        this.cancelLoad=()=>{clearTimeout(timer);reject(new Error('加载已取消'));};
        model.on('load',message=>{clearTimeout(timer);message.event==='load'&&message.result?resolve():reject(new Error('中文模型加载失败，请重新开启。'));});
        model.on('error',message=>{clearTimeout(timer);console.error('Local speech model:',message);if(this.active){this.stop();this.onFailure('语音识别异常，请重新开启。');}else reject(new Error('语音识别初始化失败，请重新开启。'));});
      });
      this.cancelLoad=null;
      if(!current())return;
      await context.audioWorklet.addModule('/voice/capture.js');
      if(!current())return;
      this.active=true;this.paused=false;this.resetRecognizer();
      const node=new AudioWorkletNode(context,'voice-capture');this.node=node;
      node.port.onmessage=e=>{if(this.active&&!this.paused)this.recognizer?.acceptWaveformFloat(e.data,context.sampleRate);};
      const source=context.createMediaStreamSource(stream);source.connect(node);
      const mute=context.createGain();mute.gain.value=0;node.connect(mute);mute.connect(context.destination);
      stream.getAudioTracks()[0].onended=()=>{if(this.active){this.stop();this.onFailure('麦克风已断开，请重新开启语音。');}};
      context.onstatechange=()=>{if(this.active&&context.state==='suspended'){this.stop();this.onFailure('语音已暂停，请保持页面在前台并重新开启。');}};
      this.onStatus('正在聆听 · 请一次说一条指令');
    }catch(error){if(current()){this.stop();this.onFailure(error instanceof DOMException&&error.name==='NotAllowedError'?'麦克风未获允许，请在浏览器的网站权限中允许麦克风后重试。':error instanceof DOMException&&error.name==='NotFoundError'?'没有找到麦克风，请检查手机或耳机连接。':error instanceof Error?error.message:'语音启动失败，请检查麦克风权限。');}}
  }
  private resetRecognizer(){
    this.recognizer?.remove();
    if(!this.model||!this.context||!this.active){this.recognizer=null;return;}
    const recognizer=new this.model.KaldiRecognizer(this.context.sampleRate,voiceGrammar);this.recognizer=recognizer;
    recognizer.on('result',message=>{if(this.active&&!this.paused&&this.recognizer===recognizer&&message.event==='result'&&message.result.text)this.onText(message.result.text,true);});
    recognizer.on('partialresult',message=>{if(this.active&&!this.paused&&this.recognizer===recognizer&&message.event==='partialresult'&&message.result.partial)this.onText(message.result.partial,false);});
    recognizer.on('error',()=>{if(this.active){this.stop();this.onFailure('语音识别异常，请重新开启。');}});
  }
  pause(value:boolean){this.paused=value;if(this.active)this.resetRecognizer();}
  stop(){
    ++this.generation;this.active=false;
    this.cancelLoad?.();this.cancelLoad=null;
    this.node?.disconnect();this.node=null;
    this.stream?.getTracks().forEach(t=>t.stop());this.stream=null;
    this.context?.close().catch(()=>{});this.context=null;
    this.recognizer?.remove();this.recognizer=null;
    // vosk-browser 0.0.8's graceful termination assumes initialization finished.
    if(this.model){if(this.model.ready)this.model.terminate();else (Reflect.get(this.model,'worker') as Worker).terminate();}this.model=null;
  }
}
