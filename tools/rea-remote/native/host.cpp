#include <juce_audio_processors/juce_audio_processors.h>
#include <juce_audio_formats/juce_audio_formats.h>
#include <iostream>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <cstring>
#include <filesystem>
#include <stdexcept>
#include <algorithm>
#include <vector>

static void require(bool ok, const char* why) { if (!ok) throw std::runtime_error(why); }
static void u32(std::ostream& o, uint32_t n) { for(int i=0;i<4;++i) o.put(char((n>>(8*i))&255)); }
static void u16(std::ostream& o, uint16_t n) { o.put(char(n&255)); o.put(char(n>>8)); }
static void saveWav(const juce::AudioBuffer<float>& a, int rate, const std::filesystem::path& path) {
    std::ofstream o(path,std::ios::binary);
    require(bool(o),"cannot create WAV");
    auto bytes=uint32_t(a.getNumSamples()*a.getNumChannels()*4);
    o.write("RIFF",4); u32(o,48+bytes); o.write("WAVEfmt ",8); u32(o,16);
    u16(o,3); u16(o,uint16_t(a.getNumChannels())); u32(o,rate);
    u32(o,rate*a.getNumChannels()*4); u16(o,uint16_t(a.getNumChannels()*4)); u16(o,32);
    o.write("fact",4); u32(o,4); u32(o,a.getNumSamples());
    o.write("data",4); u32(o,bytes);
    for(int i=0;i<a.getNumSamples();++i) for(int c=0;c<a.getNumChannels();++c) {
        float f=a.getSample(c,i); uint32_t b; std::memcpy(&b,&f,4); u32(o,b);
    }
    require(bool(o),"WAV write failed");
}
struct ParameterChange { int sample, index; float value; };
static juce::var parameterSnapshot(juce::AudioProcessor& p) {
    juce::Array<juce::var> rows;
    const auto& params=p.getParameters();
    for(int i=0;i<params.size();++i) {
        auto* param=params[i];
        auto* row=new juce::DynamicObject();
        row->setProperty("index",i);
        row->setProperty("name",param->getName(256));
        row->setProperty("label",param->getLabel());
        row->setProperty("value",double(param->getValue()));
        row->setProperty("default",double(param->getDefaultValue()));
        row->setProperty("text",param->getText(param->getValue(),128));
        row->setProperty("automatable",param->isAutomatable());
        row->setProperty("discrete",param->isDiscrete());
        row->setProperty("steps",param->getNumSteps());
        rows.add(juce::var(row));
    }
    return juce::var(rows);
}
static int exactInt(const juce::var& v,int lo,int hi) {
    require(v.isInt()||v.isInt64()||v.isDouble(),"expected numeric integer");
    const double x=double(v);
    require(std::isfinite(x)&&x>=lo&&x<=hi&&std::floor(x)==x,"integer outside range");
    return int(x);
}
static std::vector<ParameterChange> readPlan(juce::AudioProcessor& p,int frames) {
    const auto file=juce::SystemStats::getEnvironmentVariable("REA_PARAMETER_PLAN",{});
    if(file.isEmpty()) return {};
    const auto path=juce::File::getCurrentWorkingDirectory().getChildFile(file);
    require(path.existsAsFile()&&path.getSize()>0&&path.getSize()<=1024*1024,"invalid parameter plan file");
    juce::var root;
    require(juce::JSON::parse(path.loadFileAsString(),root).wasOk(),"invalid plan JSON");
    require(root.isObject(),"parameter plan must be object");
    auto* obj=root.getDynamicObject();
    for(int i=0;i<obj->getProperties().size();++i) {
        auto k=obj->getProperties().getName(i);
        require(k==juce::Identifier("initial")||k==juce::Identifier("events"),"unknown plan property");
    }
    const auto& params=p.getParameters();
    std::vector<ParameterChange> changes;
    auto read=[&](const char* key,bool scheduled) {
        if(!obj->hasProperty(key)) return;
        auto items=obj->getProperty(key);
        require(items.isArray(),"plan section must be array");
        for(const auto& item:*items.getArray()) {
            require(changes.size()<10000,"too many parameter changes");
            require(item.isObject(),"change must be object");
            auto* spec=item.getDynamicObject();
            for(int i=0;i<spec->getProperties().size();++i) {
                auto k=spec->getProperties().getName(i);
                require(k==juce::Identifier("index")||k==juce::Identifier("name")||k==juce::Identifier("value")||(scheduled&&k==juce::Identifier("sample")),"unknown change property");
            }
            const bool byIndex=spec->hasProperty("index"),byName=spec->hasProperty("name");
            require(byIndex!=byName,"specify exactly one parameter name or index");
            int index=-1;
            if(byIndex) index=exactInt(spec->getProperty("index"),0,params.size()-1);
            else {
                auto name=spec->getProperty("name");
                require(name.isString()&&name.toString().isNotEmpty(),"invalid parameter name");
                for(int i=0;i<params.size();++i) if(params[i]->getName(256)==name.toString()) {
                    require(index<0,"ambiguous parameter name; use index");
                    index=i;
                }
                require(index>=0,"parameter name not found");
            }
            require(params[index]->isAutomatable() || (!scheduled && juce::SystemStats::getEnvironmentVariable("REA_ALLOW_STATIC_CONFIGURATION",{})=="1"),"parameter is not automatable");
            auto v=spec->getProperty("value");
            require(v.isInt()||v.isInt64()||v.isDouble(),"normalized value must be numeric");
            double value=double(v);
            require(std::isfinite(value)&&value>=0&&value<=1,"normalized value outside [0,1]");
            int sample=scheduled?exactInt(spec->getProperty("sample"),0,frames-1):0;
            changes.push_back({sample,index,float(value)});
        }
    };
    read("initial",false); read("events",true);
    std::stable_sort(changes.begin(),changes.end(),[](const auto& a,const auto& b){return a.sample<b.sample;});
    for(size_t i=0;i<changes.size();++i) for(size_t j=i+1;j<changes.size()&&changes[j].sample==changes[i].sample;++j)
        require(changes[i].index!=changes[j].index,"duplicate change at same sample");
    return changes;
}
static void printJson(const char* tag,const juce::var& value) {
    std::cout<<tag<<" "<<juce::JSON::toString(value,true)<<std::endl;
}
// Capture the main stereo path explicitly. Enable only an explicitly
// requested auxiliary input, with no implicit upmix or resampling.
static juce::var busSnapshot(juce::AudioProcessor& p) {
    juce::Array<juce::var> rows;
    for(bool input: {true,false}) {
        for(int i=0;i<p.getBusCount(input);++i) {
            auto* bus=p.getBus(input,i);
            auto* row=new juce::DynamicObject();
            row->setProperty("input",input);
            row->setProperty("index",i);
            row->setProperty("name",bus->getName());
            row->setProperty("channels",bus->getNumberOfChannels());
            row->setProperty("enabled",bus->isEnabled());
            rows.add(juce::var(row));
        }
    }
    return juce::var(rows);
}
static void requireStereoEffect(juce::AudioProcessor& p, int sideChannels) {
    const auto layout=p.getBusesLayout();
    require(layout.inputBuses.size()>0 && layout.outputBuses.size()>0,
            "effect requires main input and output buses");
    require(layout.inputBuses[0]==juce::AudioChannelSet::stereo()
            && layout.outputBuses[0]==juce::AudioChannelSet::stereo(),
            "effect did not retain main stereo layout");
    require(p.getTotalNumInputChannels()==2+sideChannels && p.getTotalNumOutputChannels()==2,
            "effect retained unexpected active channels");
    if(sideChannels>0) {
        require(layout.inputBuses.size()>1,"sidechain input missing");
        require(layout.inputBuses[1]==(sideChannels==1?juce::AudioChannelSet::mono():juce::AudioChannelSet::stereo()),
                "sidechain layout mismatch");
    }
    for(int i=1;i<layout.inputBuses.size();++i)
        if(i!=1 || sideChannels==0)
            require(layout.inputBuses[i].isDisabled(),"unexpected auxiliary input active");
    for(int i=1;i<layout.outputBuses.size();++i)
        require(layout.outputBuses[i].isDisabled(),"auxiliary output still active");
}
static void configureStereoEffect(juce::AudioProcessor& p, int sideChannels) {
    auto layout=p.getBusesLayout();
    require(layout.inputBuses.size()>0 && layout.outputBuses.size()>0,
            "effect requires main input and output buses");
    layout.inputBuses.set(0,juce::AudioChannelSet::stereo());
    layout.outputBuses.set(0,juce::AudioChannelSet::stereo());
    for(int i=1;i<layout.inputBuses.size();++i)
        layout.inputBuses.set(i,juce::AudioChannelSet::disabled());
    if(sideChannels>0) {
        require(layout.inputBuses.size()>1,"plugin exposes no first auxiliary input");
        layout.inputBuses.set(1,sideChannels==1?juce::AudioChannelSet::mono():juce::AudioChannelSet::stereo());
    }
    for(int i=1;i<layout.outputBuses.size();++i)
        layout.outputBuses.set(i,juce::AudioChannelSet::disabled());
    if(p.getBusesLayout()!=layout)
        require(p.setBusesLayout(layout),"plugin rejected requested main/auxiliary layout");
    requireStereoEffect(p,sideChannels);
}
static void scanClasses(juce::AudioPluginFormatManager& manager,
                        juce::OwnedArray<juce::PluginDescription>& descriptions,
                        const char* pluginPath) {
    manager.addDefaultFormats();
    auto path=juce::File::getCurrentWorkingDirectory().getChildFile(
        juce::String::fromUTF8(pluginPath)).getFullPathName();
    for(int i=0;i<manager.getNumFormats();++i) {
        auto* format=manager.getFormat(i);
        if(format->fileMightContainThisPluginType(path)) format->findAllTypesForFile(descriptions,path);
    }
    require(!descriptions.isEmpty(),"no plugin classes found");
    for(auto* d: descriptions)
        std::cout<<"CLASS name="<<d->name<<" uid="<<d->uniqueId<<" instrument="<<d->isInstrument<<std::endl;
}

int main(int argc,char** argv) {
    try {
        const bool inventory=argc==3 && juce::String(argv[1])=="--list-classes";
        require(inventory||argc==6||argc==7,"usage: rea-native-host --list-classes <authorized plugin path> OR rea-native-host <authorized plugin path> <effect|instrument> <sample rate> <block size> <output.wav> [input.wav]");
        juce::ScopedJuceInitialiser_GUI gui;
        if(inventory) {
            juce::AudioPluginFormatManager manager;
            juce::OwnedArray<juce::PluginDescription> descriptions;
            scanClasses(manager,descriptions,argv[2]);
            std::cout<<"PASS classes="<<descriptions.size()<<std::endl;
            return 0;
        }
        const juce::String kind(argv[2]);
        require(kind=="effect"||kind=="instrument","invalid plugin kind");
        int rate=std::stoi(argv[3]), block=std::stoi(argv[4]);
        require((rate==44100||rate==48000)&&(block==128||block==512),"unsupported reference configuration");
        const bool externalInput=argc==7;
        require(!externalInput||kind=="effect","external WAV input requires an effect");
        juce::AudioBuffer<float> source;
        int frames=rate;
        if(externalInput) {
            auto inputFile=juce::File::getCurrentWorkingDirectory().getChildFile(juce::String::fromUTF8(argv[6]));
            auto outputFile=juce::File::getCurrentWorkingDirectory().getChildFile(juce::String::fromUTF8(argv[5]));
            require(inputFile!=outputFile,"input and output paths must differ");
            require(inputFile.hasFileExtension("wav"),"expected WAV input");
            juce::AudioFormatManager formats;
            formats.registerBasicFormats();
            std::unique_ptr<juce::AudioFormatReader> reader(formats.createReaderFor(inputFile));
            require(reader!=nullptr,"cannot read input WAV");
            require(reader->sampleRate==rate,"input sample rate mismatch; no implicit resampling");
            require(reader->numChannels==2,"this revision requires stereo probes; no implicit upmix");
            require(reader->lengthInSamples>0&&reader->lengthInSamples<=int64_t(rate)*120,"input length outside 0-120 seconds");
            frames=int(reader->lengthInSamples);
            source.setSize(2,frames);
            require(reader->read(&source,0,frames,0,true,true),"input WAV decode failed");
            for(int c=0;c<2;++c) for(int i=0;i<frames;++i)
                require(std::isfinite(source.getSample(c,i)),"nonfinite input sample");
        }
        // A sidechain probe is opt-in and must match the main capture
        // duration and rate exactly. It is never mixed into main input.
        juce::AudioBuffer<float> sideSource;
        int sideChannels=0;
        const auto sidePath=juce::SystemStats::getEnvironmentVariable("REA_SIDECHAIN_WAV",{});
        if(sidePath.isNotEmpty()) {
            require(kind=="effect"&&externalInput,"sidechain requires an external main WAV");
            const auto sideFile=juce::File::getCurrentWorkingDirectory().getChildFile(sidePath);
            const auto outputFile=juce::File::getCurrentWorkingDirectory().getChildFile(juce::String::fromUTF8(argv[5]));
            require(sideFile!=outputFile && !outputFile.exists(),"sidechain capture requires a new output path");
            require(sideFile.hasFileExtension("wav"),"expected sidechain WAV");
            juce::AudioFormatManager formats;
            formats.registerBasicFormats();
            std::unique_ptr<juce::AudioFormatReader> reader(formats.createReaderFor(sideFile));
            require(reader!=nullptr,"cannot read sidechain WAV");
            require(reader->sampleRate==rate && reader->lengthInSamples==frames,
                    "sidechain rate or length mismatch");
            require(reader->numChannels==1 || reader->numChannels==2,"sidechain must be mono or stereo");
            sideChannels=int(reader->numChannels);
            sideSource.setSize(sideChannels,frames);
            require(reader->read(&sideSource,0,frames,0,true,sideChannels==2),"sidechain WAV decode failed");
            for(int c=0;c<sideChannels;++c) for(int i=0;i<frames;++i)
                require(std::isfinite(sideSource.getSample(c,i)),"nonfinite sidechain sample");
        }
        juce::AudioPluginFormatManager manager;
        juce::OwnedArray<juce::PluginDescription> descriptions;
        scanClasses(manager,descriptions,argv[1]);
        const auto wanted=juce::SystemStats::getEnvironmentVariable("REA_PLUGIN_CLASS",{});
        juce::PluginDescription* selected=nullptr;
        for(auto* d: descriptions) {
            if(d->isInstrument!=(kind=="instrument") || (wanted.isNotEmpty() && d->name!=wanted)) continue;
            require(selected==nullptr,"ambiguous plugin classes; set REA_PLUGIN_CLASS to exact name");
            selected=d;
        }
        require(selected!=nullptr,"no matching plugin class");
        std::cout<<"SELECTED name="<<selected->name<<" uid="<<selected->uniqueId<<std::endl;
        juce::String error;
        auto fx=manager.createPluginInstance(*selected,rate,block,error);
        if(!fx) throw std::runtime_error(error.toStdString());
        printJson("BUSES_INITIAL",busSnapshot(*fx));
        if(kind=="effect") configureStereoEffect(*fx,sideChannels);
        require(fx->getTotalNumOutputChannels()==2,"reference requires stereo output");
        fx->setNonRealtime(true);
        fx->setRateAndBufferSizeDetails(rate,block);
        const auto changes=readPlan(*fx,frames);
        size_t nextChange=0;
        while(nextChange<changes.size() && changes[nextChange].sample==0) {
            const auto& event=changes[nextChange++];
            auto* param=fx->getParameters()[event.index];
            param->setValueNotifyingHost(event.value);
            auto* record=new juce::DynamicObject();
            record->setProperty("sample",0);
            record->setProperty("index",event.index);
            record->setProperty("requested",double(event.value));
            record->setProperty("readback",double(param->getValue()));
            printJson("PARAMETER_CHANGE",juce::var(record));
        }
        fx->prepareToPlay(rate,block);
        if(kind=="effect") requireStereoEffect(*fx,sideChannels);
        printJson("BUSES_CONFIGURED",busSnapshot(*fx));
        printJson("PARAMETERS_INITIAL",parameterSnapshot(*fx));
        juce::AudioBuffer<float> result(2,frames); result.clear();
        int channels=std::max(2,fx->getTotalNumInputChannels());
        for(int start=0;start<frames;) {
            while(nextChange<changes.size()&&changes[nextChange].sample==start) {
                const auto& event=changes[nextChange++];
                auto* param=fx->getParameters()[event.index];
                param->setValueNotifyingHost(event.value);
                auto* record=new juce::DynamicObject();
                record->setProperty("sample",start);
                record->setProperty("index",event.index);
                record->setProperty("requested",double(event.value));
                record->setProperty("readback",double(param->getValue()));
                printJson("PARAMETER_CHANGE",juce::var(record));
            }
            int n=std::min(block,frames-start);
            if(nextChange<changes.size()) n=std::min(n,changes[nextChange].sample-start);
            require(n>0,"invalid automation segment");
            juce::AudioBuffer<float> b(channels,n); b.clear();
            juce::MidiBuffer midi;
            if(externalInput) {
                for(int c=0;c<2;++c) b.copyFrom(c,0,source,c,start,n);
            } else if(kind=="effect") for(int c=0;c<2;++c) for(int i=0;i<n;++i)
                b.setSample(c,i,float((c?0.08:0.1)*std::sin(juce::MathConstants<double>::twoPi*(c?700:1000)*(start+i)/rate)));
            if(sideChannels>0) {
                auto sideBus=fx->getBusBuffer(b,true,1);
                require(sideBus.getNumChannels()==sideChannels,"sidechain process buffer mismatch");
                for(int c=0;c<sideChannels;++c)
                    sideBus.copyFrom(c,0,sideSource,c,start,n);
            }
            if(kind=="instrument") {
                for(int event : {rate/20,rate*55/100}) if(event>=start&&event<start+n)
                    midi.addEvent(event==rate/20?juce::MidiMessage::noteOn(1,60,juce::uint8(100)):juce::MidiMessage::noteOff(1,60),event-start);
            }
            fx->processBlock(b,midi);
            for(int c=0;c<2;++c) result.copyFrom(c,start,b,c,0,n);
            start+=n;
        }
        require(nextChange==changes.size(),"unapplied parameter events");
        printJson("PARAMETERS_FINAL",parameterSnapshot(*fx));
        double sum=0;
        for(int c=0;c<2;++c) for(int i=0;i<frames;++i) {
            float x=result.getSample(c,i); require(std::isfinite(x),"nonfinite output"); sum+=double(x)*x;
        }
        double rms=std::sqrt(sum/(2.0*frames)); if(!externalInput) require(rms>1e-6,"silent reference");
        saveWav(result,rate,std::filesystem::u8path(argv[5]));
        std::cout<<"PASS sample_rate="<<rate<<" block="<<block<<" rms="<<rms<<" latency="<<fx->getLatencySamples()<<" frames="<<frames<<" external_input="<<externalInput<<" sidechain_channels="<<sideChannels<<std::endl;
        fx->releaseResources();
        return 0;
    } catch(const std::exception& e) { std::cerr<<"FAIL "<<e.what()<<std::endl; return 1; }
}
