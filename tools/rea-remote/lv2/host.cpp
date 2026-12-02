// REA LV2 adapter: stereo audio and scalar control ports only, fail closed otherwise.
#include <lilv/lilv.h>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <memory>
#include <stdexcept>
#include <vector>
#include <algorithm>
#include <limits>
static void require(bool ok,const char* msg){if(!ok)throw std::runtime_error(msg);}
static void u32(std::ostream& o,uint32_t n){for(int i=0;i<4;++i)o.put(char((n>>(8*i))&255));}
static void u16(std::ostream& o,uint16_t n){o.put(char(n&255));o.put(char(n>>8));}
int main(int argc,char** argv){
 try{
  require(argc==6,"usage: rea-lv2 <URI> <44100|48000> <128|512> <output.wav> <control-symbol=value|->");
  int rate=std::stoi(argv[2]),block=std::stoi(argv[3]);
  require((rate==44100||rate==48000)&&(block==128||block==512),"invalid rate or block");
  std::unique_ptr<LilvWorld,decltype(&lilv_world_free)> world(lilv_world_new(),lilv_world_free);
  require(bool(world),"world creation failed"); lilv_world_load_all(world.get());
  auto node=[&](const char* uri){return std::unique_ptr<LilvNode,decltype(&lilv_node_free)>(lilv_new_uri(world.get(),uri),lilv_node_free);};
  auto uri=node(argv[1]); require(bool(uri),"invalid URI");
  auto* plugin=lilv_plugins_get_by_uri(lilv_world_get_all_plugins(world.get()),uri.get());
  require(plugin,"plugin URI not found");
  std::unique_ptr<LilvNodes,decltype(&lilv_nodes_free)> required(lilv_plugin_get_required_features(plugin),lilv_nodes_free);
  require(!required||lilv_nodes_size(required.get())==0,"required feature unsupported");
  auto audio=node("http://lv2plug.in/ns/lv2core#AudioPort"),control=node("http://lv2plug.in/ns/lv2core#ControlPort");
  auto input=node("http://lv2plug.in/ns/lv2core#InputPort"),output=node("http://lv2plug.in/ns/lv2core#OutputPort");
  auto count=lilv_plugin_get_num_ports(plugin); require(count>0&&count<=256,"invalid port count");
  std::vector<float> min(count),max(count),def(count),values(count);
  lilv_plugin_get_port_ranges_float(plugin,min.data(),max.data(),def.data());
  std::vector<uint32_t> ins,outs;
  std::vector<bool> isControl(count,false);
  std::string requested(argv[5]); auto eq=requested.find('='); bool changed=false;
  require(requested=="-"||(eq!=std::string::npos&&eq>0&&eq+1<requested.size()),"invalid control assignment");
  for(uint32_t i=0;i<count;++i){
   auto* p=lilv_plugin_get_port_by_index(plugin,i); require(p,"missing port");
   bool in=lilv_port_is_a(plugin,p,input.get()),out=lilv_port_is_a(plugin,p,output.get());
   require(in!=out,"ambiguous port direction");
   bool au=lilv_port_is_a(plugin,p,audio.get()),co=lilv_port_is_a(plugin,p,control.get());
   require(au!=co,"unsupported port type");
   if(au){(in?ins:outs).push_back(i);continue;}
   isControl[i]=true;
   auto* symbol=lilv_port_get_symbol(plugin,p); require(symbol,"missing control symbol");
   std::string name=lilv_node_as_string(symbol);
   if(in){
    require(std::isfinite(def[i]),"control input has no finite default");
    values[i]=def[i];
    if(requested!="-"&&name==requested.substr(0,eq)){
     require(!changed,"duplicate control symbol"); size_t n=0;
     auto value=std::stof(requested.substr(eq+1),&n);
     require(n==requested.size()-eq-1&&std::isfinite(value),"invalid control value");
     require(std::isfinite(min[i])&&std::isfinite(max[i])&&value>=min[i]&&value<=max[i],"control outside declared range");
     values[i]=value; changed=true;
    }
    std::cout<<"CONTROL index="<<i<<" symbol="<<name<<" default="<<def[i]<<" value="<<values[i]<<"\n";
   }
  }
  require(requested=="-"||changed,"control symbol not found");
  require(ins.size()==2&&outs.size()==2,"only two inputs and two outputs supported");
  std::unique_ptr<LilvInstance,decltype(&lilv_instance_free)> instance(lilv_plugin_instantiate(plugin,rate,nullptr),lilv_instance_free);
  require(bool(instance),"LV2 instantiate failed");
  std::vector<float> left(block),right(block),outL(block),outR(block),result(2*rate);
  for(uint32_t i=0;i<count;++i) if(isControl[i]) lilv_instance_connect_port(instance.get(),i,&values[i]);
  lilv_instance_connect_port(instance.get(),ins[0],left.data()); lilv_instance_connect_port(instance.get(),ins[1],right.data());
  lilv_instance_connect_port(instance.get(),outs[0],outL.data()); lilv_instance_connect_port(instance.get(),outs[1],outR.data());
  lilv_instance_activate(instance.get());
  for(int start=0;start<rate;start+=block){
   int n=std::min(block,rate-start);
   for(int i=0;i<n;++i){left[i]=float(.1*std::sin(6.283185307179586*1000*(start+i)/rate));right[i]=float(.08*std::sin(6.283185307179586*700*(start+i)/rate));}
   std::fill(outL.begin(),outL.end(),0);std::fill(outR.begin(),outR.end(),0);
   lilv_instance_run(instance.get(),n);
   for(int i=0;i<n;++i){require(std::isfinite(outL[i])&&std::isfinite(outR[i]),"nonfinite output");result[2*(start+i)]=outL[i];result[2*(start+i)+1]=outR[i];}
  }
  lilv_instance_deactivate(instance.get());
  double sum=0;for(float v:result)sum+=double(v)*v;
  std::ofstream o(argv[4],std::ios::binary);require(bool(o),"cannot open output");
  uint32_t bytes=uint32_t(result.size()*4);
  o.write("RIFF",4);u32(o,48+bytes);o.write("WAVEfmt ",8);u32(o,16);u16(o,3);u16(o,2);u32(o,rate);u32(o,rate*8);u16(o,8);u16(o,32);
  o.write("fact",4);u32(o,4);u32(o,rate);o.write("data",4);u32(o,bytes);
  for(float v:result){uint32_t b;std::memcpy(&b,&v,4);u32(o,b);}require(bool(o),"WAV write failed");
  std::cout<<"PASS sample_rate="<<rate<<" block="<<block<<" rms="<<std::sqrt(sum/result.size())<<" frames="<<rate<<"\n";
  return 0;
 }catch(const std::exception& e){std::cerr<<"FAIL "<<e.what()<<"\n";return 1;}
}
