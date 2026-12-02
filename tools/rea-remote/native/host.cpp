#include <juce_audio_processors/juce_audio_processors.h>
#include <juce_audio_formats/juce_audio_formats.h>
#include <iostream>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <cstring>
#include <filesystem>
#include <stdexcept>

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
int main(int argc,char** argv) {
    try {
        require(argc==6,"usage: rea-native-host <authorized plugin path> <effect|instrument> <sample rate> <block size> <output.wav>");
        juce::ScopedJuceInitialiser_GUI gui;
        const juce::String kind(argv[2]);
        require(kind=="effect"||kind=="instrument","invalid plugin kind");
        int rate=std::stoi(argv[3]), block=std::stoi(argv[4]);
        require((rate==44100||rate==48000)&&(block==128||block==512),"unsupported reference configuration");
        juce::AudioPluginFormatManager manager;
        manager.addDefaultFormats();
        juce::OwnedArray<juce::PluginDescription> descriptions;
        auto path=juce::File::getCurrentWorkingDirectory().getChildFile(juce::String::fromUTF8(argv[1])).getFullPathName();
        for(int i=0;i<manager.getNumFormats();++i) {
            auto* format=manager.getFormat(i);
            if(format->fileMightContainThisPluginType(path)) format->findAllTypesForFile(descriptions,path);
        }
        juce::PluginDescription* selected=nullptr;
        for(auto* d: descriptions) if(d->isInstrument==(kind=="instrument")) {
            require(selected==nullptr,"ambiguous plugin classes; explicit class selection required");
            selected=d;
        }
        require(selected!=nullptr,"no matching plugin class");
        juce::String error;
        auto fx=manager.createPluginInstance(*selected,rate,block,error);
        if(!fx) throw std::runtime_error(error.toStdString());
        require(fx->getTotalNumOutputChannels()==2,"reference requires stereo output");
        if(kind=="effect") require(fx->getTotalNumInputChannels()==2,"reference requires stereo input");
        fx->setNonRealtime(true);
        fx->setRateAndBufferSizeDetails(rate,block);
        fx->prepareToPlay(rate,block);
        juce::AudioBuffer<float> result(2,rate); result.clear();
        int channels=std::max(2,fx->getTotalNumInputChannels());
        for(int start=0;start<rate;start+=block) {
            int n=std::min(block,rate-start);
            juce::AudioBuffer<float> b(channels,n); b.clear();
            juce::MidiBuffer midi;
            if(kind=="effect") for(int c=0;c<2;++c) for(int i=0;i<n;++i)
                b.setSample(c,i,float((c?0.08:0.1)*std::sin(juce::MathConstants<double>::twoPi*(c?700:1000)*(start+i)/rate)));
            if(kind=="instrument") {
                for(int event : {rate/20,rate*55/100}) if(event>=start&&event<start+n)
                    midi.addEvent(event==rate/20?juce::MidiMessage::noteOn(1,60,juce::uint8(100)):juce::MidiMessage::noteOff(1,60),event-start);
            }
            fx->processBlock(b,midi);
            for(int c=0;c<2;++c) result.copyFrom(c,start,b,c,0,n);
        }
        double sum=0;
        for(int c=0;c<2;++c) for(int i=0;i<rate;++i) {
            float x=result.getSample(c,i); require(std::isfinite(x),"nonfinite output"); sum+=double(x)*x;
        }
        double rms=std::sqrt(sum/(2*rate)); require(rms>1e-6,"silent reference");
        saveWav(result,rate,std::filesystem::u8path(argv[5]));
        std::cout<<"PASS sample_rate="<<rate<<" block="<<block<<" rms="<<rms<<" latency="<<fx->getLatencySamples()<<std::endl;
        fx->releaseResources();
        return 0;
    } catch(const std::exception& e) { std::cerr<<"FAIL "<<e.what()<<std::endl; return 1; }
}
