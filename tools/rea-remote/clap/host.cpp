// REA CLAP Linux: offline stereo effect reference adapter, no GUI or MIDI.
#include <clap/clap.h>
#include <dlfcn.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <vector>
#include <string>
static void need(bool ok,const char* why){if(!ok)throw std::runtime_error(why);}
struct Module {
 void* handle=nullptr; const clap_plugin_entry_t* entry=nullptr; bool initialized=false;
 ~Module(){if(initialized)entry->deinit();if(handle)dlclose(handle);}
};
struct Plugin {
 const clap_plugin_t* p=nullptr;bool active=false,processing=false;
 ~Plugin(){if(p){if(processing)p->stop_processing(p);if(active)p->deactivate(p);p->destroy(p);}}
};
struct HostFlags{bool restart=false,callback=false;};
static const void* extension(const clap_host_t*,const char*){return nullptr;}
static void restart(const clap_host_t*h){static_cast<HostFlags*>(h->host_data)->restart=true;}
static void requestProcess(const clap_host_t*){}
static void callback(const clap_host_t*h){static_cast<HostFlags*>(h->host_data)->callback=true;}
struct Events { const clap_event_header_t* event=nullptr; };
static uint32_t eventCount(const clap_input_events_t* e){return static_cast<Events*>(e->ctx)->event?1:0;}
static const clap_event_header_t* eventGet(const clap_input_events_t*e,uint32_t i){return i==0?static_cast<Events*>(e->ctx)->event:nullptr;}
static bool outputPush(const clap_output_events_t*,const clap_event_header_t*){return false;}
static void u32(std::ostream&o,uint32_t n){for(int i=0;i<4;++i)o.put(char((n>>(8*i))&255));}
static void u16(std::ostream&o,uint16_t n){o.put(char(n&255));o.put(char(n>>8));}
static void wav(const char* path,const std::vector<float>&s,int rate){
 std::ofstream o(path,std::ios::binary);need(bool(o),"output open failed");
 uint32_t bytes=uint32_t(s.size()*4);
 o.write("RIFF",4);u32(o,48+bytes);o.write("WAVEfmt ",8);u32(o,16);
 u16(o,3);u16(o,2);u32(o,rate);u32(o,rate*8);u16(o,8);u16(o,32);
 o.write("fact",4);u32(o,4);u32(o,rate);o.write("data",4);u32(o,bytes);
 for(float f:s){uint32_t b;std::memcpy(&b,&f,4);u32(o,b);}need(bool(o),"output write failed");
}
int main(int argc,char**argv){
 try{
  need(argc==7,"usage: rea-clap <plugin.clap> <plugin-id> <44100|48000> <128|512> <output.wav> <param-id=value|->");
  int rate=std::stoi(argv[3]),block=std::stoi(argv[4]);
  need((rate==44100||rate==48000)&&(block==128||block==512),"invalid rate/block");
  Module m;m.handle=dlopen(argv[1],RTLD_NOW|RTLD_LOCAL);need(m.handle,"dlopen failed");
  m.entry=static_cast<const clap_plugin_entry_t*>(dlsym(m.handle,"clap_entry"));
  need(m.entry&&clap_version_is_compatible(m.entry->clap_version),"missing or incompatible CLAP entry");
  need(m.entry->init(argv[1]),"entry init failed");m.initialized=true;
  auto* factory=static_cast<const clap_plugin_factory_t*>(m.entry->get_factory(CLAP_PLUGIN_FACTORY_ID));
  need(factory,"plugin factory missing");
  bool found=false;
  for(uint32_t i=0;i<factory->get_plugin_count(factory);++i){
   auto*d=factory->get_plugin_descriptor(factory,i);need(d&&d->id,"invalid descriptor");
   std::cout<<"CLASS id="<<d->id<<" name="<<d->name<<"\n";if(std::string(argv[2])==d->id)found=true;
  }
  need(found,"unknown plugin ID");
  HostFlags flags;clap_host_t host{};host.clap_version=CLAP_VERSION;host.host_data=&flags;
  host.name="REA Offline Host";host.vendor="REA";host.url="https://github.com/1993velezpadilla-source/Drag-mini";host.version="0.1";
  host.get_extension=extension;host.request_restart=restart;host.request_process=requestProcess;host.request_callback=callback;
  Plugin plugin;plugin.p=factory->create_plugin(factory,&host,argv[2]);need(plugin.p,"create failed");
  auto*p=plugin.p;need(p->init(p),"plugin init failed");
  auto*ports=static_cast<const clap_plugin_audio_ports_t*>(p->get_extension(p,CLAP_EXT_AUDIO_PORTS));
  need(ports&&ports->count(p,true)==1&&ports->count(p,false)==1,"requires single input/output audio port");
  clap_audio_port_info_t in{},out{};need(ports->get(p,0,true,&in)&&ports->get(p,0,false,&out),"port lookup failed");
  need(in.channel_count==2&&out.channel_count==2,"requires stereo ports");
  auto*params=static_cast<const clap_plugin_params_t*>(p->get_extension(p,CLAP_EXT_PARAMS));
  std::string assignment(argv[6]);clap_event_param_value_t event{};bool change=assignment!="-";
  if(params)for(uint32_t i=0;i<params->count(p);++i){
   clap_param_info_t info{};need(params->get_info(p,i,&info),"parameter lookup failed");
   double value=0;need(params->get_value(p,info.id,&value),"parameter value unavailable");
   std::cout<<"PARAM id="<<info.id<<" name="<<info.name<<" value="<<value<<"\n";
  }
  if(change){
   need(params,"no parameter extension");auto eq=assignment.find('=');need(eq!=std::string::npos&&eq>0,"bad assignment");
   size_t used=0;auto id=std::stoull(assignment.substr(0,eq),&used);need(used==eq&&id<CLAP_INVALID_ID,"bad parameter ID");
   auto val=std::stod(assignment.substr(eq+1),&used);need(used==assignment.size()-eq-1&&std::isfinite(val),"bad value");
   bool valid=false;clap_param_info_t info{};
   for(uint32_t i=0;i<params->count(p);++i){need(params->get_info(p,i,&info),"parameter lookup failed");if(info.id==id){valid=true;break;}}
   need(valid&&!(info.flags&CLAP_PARAM_IS_READONLY)&&(info.flags&CLAP_PARAM_IS_AUTOMATABLE),"parameter not writable/automatable");
   need(val>=info.min_value&&val<=info.max_value,"value outside range");
   event.header.size=sizeof(event);event.header.time=0;event.header.space_id=CLAP_CORE_EVENT_SPACE_ID;event.header.type=CLAP_EVENT_PARAM_VALUE;
   event.param_id=info.id;event.cookie=info.cookie;event.note_id=-1;event.port_index=-1;event.channel=-1;event.key=-1;event.value=val;
  }
  auto*render=static_cast<const clap_plugin_render_t*>(p->get_extension(p,CLAP_EXT_RENDER));
  if(render)need(render->set(p,CLAP_RENDER_OFFLINE),"offline render rejected");
  need(p->activate(p,rate,1,block),"activation failed");plugin.active=true;
  need(p->start_processing(p),"start failed");plugin.processing=true;
  std::vector<float> l(block),r(block),ol(block),orr(block),result(2*rate);
  float* ins[]={l.data(),r.data()};float* outs[]={ol.data(),orr.data()};
  clap_audio_buffer_t ib{},ob{};ib.data32=ins;ob.data32=outs;ib.channel_count=ob.channel_count=2;
  Events events;clap_input_events_t ie{};ie.ctx=&events;ie.size=eventCount;ie.get=eventGet;
  clap_output_events_t oe{};oe.try_push=outputPush;
  for(int start=0;start<rate;start+=block){
   int n=std::min(block,rate-start);
   for(int i=0;i<n;++i){l[i]=float(.1*std::sin(6.283185307179586*1000*(start+i)/rate));r[i]=float(.08*std::sin(6.283185307179586*700*(start+i)/rate));}
   std::fill(ol.begin(),ol.end(),0);std::fill(orr.begin(),orr.end(),0);
   events.event=change&&start==0?&event.header:nullptr;
   clap_process_t pr{};pr.steady_time=start;pr.frames_count=n;pr.audio_inputs=&ib;pr.audio_outputs=&ob;pr.audio_inputs_count=pr.audio_outputs_count=1;pr.in_events=&ie;pr.out_events=&oe;
   need(p->process(p,&pr)!=CLAP_PROCESS_ERROR,"CLAP process error");need(!flags.restart,"plugin requested unsupported restart");
   for(int i=0;i<n;++i){need(std::isfinite(ol[i])&&std::isfinite(orr[i]),"nonfinite output");result[2*(start+i)]=ol[i];result[2*(start+i)+1]=orr[i];}
  }
  p->stop_processing(p);plugin.processing=false;p->deactivate(p);plugin.active=false;
  if(flags.callback)p->on_main_thread(p);
  if(change){double v=0;need(params->get_value(p,event.param_id,&v),"parameter readback failed");std::cout<<"READBACK "<<v<<"\n";}
  double sum=0;for(float x:result)sum+=double(x)*x;
  wav(argv[5],result,rate);std::cout<<"PASS sample_rate="<<rate<<" block="<<block<<" rms="<<std::sqrt(sum/result.size())<<"\n";
  return 0;
 }catch(const std::exception&e){std::cerr<<"FAIL "<<e.what()<<"\n";return 1;}
}
