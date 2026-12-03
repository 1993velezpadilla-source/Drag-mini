// REA Audio Unit effect adapter for installed, authorized macOS components.
#include <AudioToolbox/AudioToolbox.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
static void need(bool ok,const char* why){if(!ok)throw std::runtime_error(why);}
static void status(OSStatus s,const char* why){if(s)throw std::runtime_error(std::string(why)+" OSStatus="+std::to_string(s));}
static UInt32 fourcc(const std::string&s){need(s.size()==4,"expected four-character code");UInt32 n=0;for(unsigned char c:s)n=(n<<8)|c;return n;}
struct Unit {AudioUnit au=nullptr;bool initialized=false;~Unit(){if(au){if(initialized)AudioUnitUninitialize(au);AudioComponentInstanceDispose(au);}}};
struct Input {int rate;std::vector<float> scratch;};
struct StereoBuffers { UInt32 mNumberBuffers; AudioBuffer mBuffers[2]; };
static OSStatus pull(void* ctx,AudioUnitRenderActionFlags*,const AudioTimeStamp* t,UInt32,UInt32 n,AudioBufferList* b){
 auto&i=*static_cast<Input*>(ctx);
 if(!t||!(t->mFlags&kAudioTimeStampSampleTimeValid)||!b||b->mNumberBuffers!=2||n>i.scratch.size()/2)return kAudio_ParamError;
 for(UInt32 c=0;c<2;++c){
  auto&buf=b->mBuffers[c];
  if(buf.mNumberChannels!=1||(buf.mData&&buf.mDataByteSize<n*4))return kAudio_ParamError;
  float* p=buf.mData?static_cast<float*>(buf.mData):i.scratch.data()+c*(i.scratch.size()/2);
  const double freq=c?6000:200;
  for(UInt32 j=0;j<n;++j){double x=t->mSampleTime+j;p[j]=float(.1*std::sin(6.283185307179586*freq*x/i.rate));}
  buf.mData=p;buf.mDataByteSize=n*4;
 }
 return noErr;
}
static void u32(std::ostream&o,uint32_t n){for(int i=0;i<4;++i)o.put(char((n>>(8*i))&255));}
static void u16(std::ostream&o,uint16_t n){o.put(char(n&255));o.put(char(n>>8));}
static void wav(const char* path,const std::vector<float>&s,int rate){
 std::ofstream o(path,std::ios::binary);need(bool(o),"output open failed");
 uint32_t bytes=uint32_t(s.size()*4);
 o.write("RIFF",4);u32(o,48+bytes);o.write("WAVEfmt ",8);u32(o,16);u16(o,3);u16(o,2);u32(o,rate);u32(o,rate*8);u16(o,8);u16(o,32);
 o.write("fact",4);u32(o,4);u32(o,rate);o.write("data",4);u32(o,bytes);
 for(float f:s){uint32_t b;std::memcpy(&b,&f,4);u32(o,b);}need(bool(o),"output write failed");
}
int main(int argc,char**argv){
 try{
  need(argc==7,"usage: rea-au <subtype4cc> <manufacturer4cc> <44100|48000> <128|512> <output.wav> <global-id=value|->");
  int rate=std::stoi(argv[3]),block=std::stoi(argv[4]);
  need((rate==44100||rate==48000)&&(block==128||block==512),"invalid rate/block");
  AudioComponentDescription d{};d.componentType=kAudioUnitType_Effect;d.componentSubType=fourcc(argv[1]);d.componentManufacturer=fourcc(argv[2]);
  auto component=AudioComponentFindNext(nullptr,&d);need(component,"effect component unavailable");
  Input input{rate,std::vector<float>(2*block)};
  Unit unit;status(AudioComponentInstanceNew(component,&unit.au),"instantiate");
  auto au=unit.au;
  UInt32 maxFrames=UInt32(block);status(AudioUnitSetProperty(au,kAudioUnitProperty_MaximumFramesPerSlice,kAudioUnitScope_Global,0,&maxFrames,sizeof(maxFrames)),"maximum frames");
  AudioStreamBasicDescription fmt{};fmt.mSampleRate=rate;fmt.mFormatID=kAudioFormatLinearPCM;fmt.mFormatFlags=kAudioFormatFlagsNativeFloatPacked|kAudioFormatFlagIsNonInterleaved;
  fmt.mBytesPerPacket=fmt.mBytesPerFrame=4;fmt.mFramesPerPacket=1;fmt.mChannelsPerFrame=2;fmt.mBitsPerChannel=32;
  status(AudioUnitSetProperty(au,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Input,0,&fmt,sizeof(fmt)),"input format");
  status(AudioUnitSetProperty(au,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Output,0,&fmt,sizeof(fmt)),"output format");
  UInt32 size=0;status(AudioUnitGetPropertyInfo(au,kAudioUnitProperty_ParameterList,kAudioUnitScope_Global,0,&size,nullptr),"parameter list size");
  need(size%sizeof(AudioUnitParameterID)==0&&size<=65536,"invalid parameter list size");
  std::vector<AudioUnitParameterID> ids(size/sizeof(AudioUnitParameterID));
  if(size)status(AudioUnitGetProperty(au,kAudioUnitProperty_ParameterList,kAudioUnitScope_Global,0,ids.data(),&size),"parameter list");
  std::string assignment=argv[6];bool change=assignment!="-";AudioUnitParameterID chosen=0;float target=0;
  if(change){auto eq=assignment.find('=');need(eq!=std::string::npos&&eq>0,"bad assignment");size_t used=0;auto id=std::stoull(assignment.substr(0,eq),&used);need(used==eq&&id<=UINT32_MAX,"bad parameter ID");chosen=AudioUnitParameterID(id);target=std::stof(assignment.substr(eq+1),&used);need(used==assignment.size()-eq-1&&std::isfinite(target),"bad parameter value");}
  bool found=false;
  for(auto id:ids){
   AudioUnitParameterInfo info{};UInt32 n=sizeof(info);status(AudioUnitGetProperty(au,kAudioUnitProperty_ParameterInfo,kAudioUnitScope_Global,id,&info,&n),"parameter info");
   std::cout<<"PARAM id="<<id<<" min="<<info.minValue<<" max="<<info.maxValue<<" default="<<info.defaultValue<<"\n";
   if(change&&id==chosen){found=true;need(info.flags&kAudioUnitParameterFlag_IsWritable,"parameter not writable");need(target>=info.minValue&&target<=info.maxValue,"parameter outside range");}
   if((info.flags&kAudioUnitParameterFlag_CFNameRelease)&&info.cfNameString)CFRelease(info.cfNameString);
  }
  need(!change||found,"parameter ID not found");
  AURenderCallbackStruct cb{pull,&input};status(AudioUnitSetProperty(au,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,0,&cb,sizeof(cb)),"input callback");
  status(AudioUnitInitialize(au),"initialize");unit.initialized=true;
  if(change){status(AudioUnitSetParameter(au,chosen,kAudioUnitScope_Global,0,target,0),"set parameter");AudioUnitParameterValue v=0;status(AudioUnitGetParameter(au,chosen,kAudioUnitScope_Global,0,&v),"read parameter");std::cout<<"READBACK "<<v<<"\n";}
  std::vector<float> out(2*block),result(2*rate);
  for(int start=0;start<rate;start+=block){
   UInt32 n=std::min(block,rate-start);std::fill(out.begin(),out.end(),0);
   AudioTimeStamp t{};t.mSampleTime=start;t.mFlags=kAudioTimeStampSampleTimeValid;
   StereoBuffers buffers{};buffers.mNumberBuffers=2;
   for(UInt32 c=0;c<2;++c){buffers.mBuffers[c].mNumberChannels=1;buffers.mBuffers[c].mDataByteSize=n*4;buffers.mBuffers[c].mData=out.data()+c*block;}
   AudioUnitRenderActionFlags flags=0;status(AudioUnitRender(au,&flags,&t,0,n,reinterpret_cast<AudioBufferList*>(&buffers)),"render");
   for(UInt32 c=0;c<2;++c){
    need(buffers.mBuffers[c].mData&&buffers.mBuffers[c].mDataByteSize>=n*4,"invalid output buffer");
    auto*p=static_cast<float*>(buffers.mBuffers[c].mData);
    for(UInt32 i=0;i<n;++i){need(std::isfinite(p[i]),"nonfinite output");result[2*(start+i)+c]=p[i];}
   }
  }
  double sum=0;for(float v:result)sum+=double(v)*v;need(sum>0,"silent output");
  wav(argv[5],result,rate);std::cout<<"PASS sample_rate="<<rate<<" block="<<block<<" rms="<<std::sqrt(sum/result.size())<<"\n";
  return 0;
 }catch(const std::exception&e){std::cerr<<"FAIL "<<e.what()<<"\n";return 1;}
}
