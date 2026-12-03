// Independent CLAP stereo gain fixture for REA host qualification.
#include <clap/clap.h>
#include <cstdlib>
#include <cstring>
#include <cstdio>
#include <new>
static const char* features[]={CLAP_PLUGIN_FEATURE_AUDIO_EFFECT,CLAP_PLUGIN_FEATURE_STEREO,nullptr};
static const clap_plugin_descriptor_t desc={CLAP_VERSION,"org.rea.reference.gain","REA Gain","REA","https://github.com/1993velezpadilla-source/Drag-mini","","","1.0","Reference fixture",features};
struct Gain{clap_plugin_t plugin{};double value=1;};
static Gain* self(const clap_plugin_t*p){return static_cast<Gain*>(p->plugin_data);}
static bool init(const clap_plugin_t*){return true;}
static void destroy(const clap_plugin_t*p){delete self(p);}
static bool activate(const clap_plugin_t*,double,uint32_t,uint32_t){return true;}
static void noop(const clap_plugin_t*){}
static bool start(const clap_plugin_t*){return true;}
static uint32_t portCount(const clap_plugin_t*,bool){return 1;}
static bool portGet(const clap_plugin_t*,uint32_t i,bool input,clap_audio_port_info_t*info){
 if(i)return false;*info={};info->id=input?0:1;std::snprintf(info->name,sizeof(info->name),"%s",input?"Input":"Output");
 info->flags=CLAP_AUDIO_PORT_IS_MAIN;info->channel_count=2;info->port_type=CLAP_PORT_STEREO;info->in_place_pair=CLAP_INVALID_ID;return true;
}
static const clap_plugin_audio_ports_t ports={portCount,portGet};
static uint32_t paramCount(const clap_plugin_t*){return 1;}
static bool paramInfo(const clap_plugin_t*,uint32_t i,clap_param_info_t*info){
 if(i)return false;*info={};info->id=7;info->flags=CLAP_PARAM_IS_AUTOMATABLE;
 std::snprintf(info->name,sizeof(info->name),"Gain");info->min_value=0;info->max_value=2;info->default_value=1;return true;
}
static bool paramValue(const clap_plugin_t*p,clap_id id,double*v){if(id!=7)return false;*v=self(p)->value;return true;}
static bool toText(const clap_plugin_t*,clap_id id,double v,char*t,uint32_t n){return id==7&&n>0&&std::snprintf(t,n,"%.3f",v)>=0;}
static bool fromText(const clap_plugin_t*,clap_id id,const char*t,double*v){if(id!=7)return false;char*end;*v=std::strtod(t,&end);return end!=t&&*end==0&&*v>=0&&*v<=2;}
static void apply(const clap_plugin_t*p,const clap_event_header_t*h){
 if(h&&h->space_id==CLAP_CORE_EVENT_SPACE_ID&&h->type==CLAP_EVENT_PARAM_VALUE&&h->size>=sizeof(clap_event_param_value_t)){
  auto*e=reinterpret_cast<const clap_event_param_value_t*>(h);if(e->param_id==7&&e->value>=0&&e->value<=2)self(p)->value=e->value;
 }
}
static void flush(const clap_plugin_t*p,const clap_input_events_t*i,const clap_output_events_t*){for(uint32_t k=0;k<i->size(i);++k)apply(p,i->get(i,k));}
static const clap_plugin_params_t params={paramCount,paramInfo,paramValue,toText,fromText,flush};
static clap_process_status process(const clap_plugin_t*p,const clap_process_t*pr){
 if(pr->audio_inputs_count!=1||pr->audio_outputs_count!=1)return CLAP_PROCESS_ERROR;
 auto*events=pr->in_events;uint32_t next=0,count=events?events->size(events):0;
 for(uint32_t i=0;i<pr->frames_count;++i){
  while(next<count&&events->get(events,next)->time==i)apply(p,events->get(events,next++));
  for(int c=0;c<2;++c)pr->audio_outputs[0].data32[c][i]=float(pr->audio_inputs[0].data32[c][i]*self(p)->value);
 }
 return CLAP_PROCESS_CONTINUE;
}
static const void* extension(const clap_plugin_t*,const char*id){
 if(!std::strcmp(id,CLAP_EXT_AUDIO_PORTS))return &ports;
 if(!std::strcmp(id,CLAP_EXT_PARAMS))return &params;return nullptr;
}
static uint32_t count(const clap_plugin_factory_t*){return 1;}
static const clap_plugin_descriptor_t* descriptor(const clap_plugin_factory_t*,uint32_t i){return i?nullptr:&desc;}
static const clap_plugin_t* create(const clap_plugin_factory_t*,const clap_host_t*host,const char*id){
 if(!clap_version_is_compatible(host->clap_version)||std::strcmp(id,desc.id))return nullptr;
 auto*g=new(std::nothrow) Gain;if(!g)return nullptr;
 auto&p=g->plugin;p.desc=&desc;p.plugin_data=g;p.init=init;p.destroy=destroy;p.activate=activate;p.deactivate=noop;
 p.start_processing=start;p.stop_processing=noop;p.reset=noop;p.process=process;p.get_extension=extension;p.on_main_thread=noop;return &p;
}
static const clap_plugin_factory_t factory={count,descriptor,create};
static bool entryInit(const char*){return true;}
static void entryDeinit(){}
static const void* getFactory(const char*id){return std::strcmp(id,CLAP_PLUGIN_FACTORY_ID)?nullptr:&factory;}
extern "C" CLAP_EXPORT const clap_plugin_entry_t clap_entry={CLAP_VERSION,entryInit,entryDeinit,getFactory};
