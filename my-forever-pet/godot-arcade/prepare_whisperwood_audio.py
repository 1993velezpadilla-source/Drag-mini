"""Prepare original licensed field recordings for the Godot audio bank.
No Freesound credentials or preview scraping. Supply the original WAV files
downloaded through the authors' source pages. Retains provenance.
Requires ffmpeg, ffprobe and Python 3.
"""
import hashlib,json,pathlib,subprocess,sys,wave,math,array
SOURCES={
 "wind":(405140,"Mjeno","Autumn leaves falling on forest floor, moderate wind (loopable)"),
 "birds":(723913,"Magnesus","Forest birds - ambient seamless loop"),
 "crickets":(521843,"MrFossy","Outdoors_Night_CricketsLoop.wav"),
}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    source,dest=map(pathlib.Path,sys.argv[1:])
    files={role:source/(str(spec[0])+".wav") for role,spec in SOURCES.items()}
    for role,p in files.items():
        if not p.is_file():raise FileNotFoundError("Original licensed recording required: "+str(p))
        if not 1000<p.stat().st_size<=100*1024*1024:raise ValueError("Invalid source size")
    dest.mkdir(parents=True,exist_ok=False)
    rows=[]
    for role,(sid,author,title) in SOURCES.items():
        src=files[role];out=dest/(role+".wav")
        # Preserve stereo and 48kHz; leave headroom and remove DC/subsonic rumble.
        subprocess.run(["ffmpeg","-nostdin","-v","error","-i",str(src),"-map","0:a:0","-af","highpass=f=32,volume=-3dB","-ar","48000","-ac","2","-c:a","pcm_s16le",str(out)],check=True)
        with wave.open(str(out),"rb") as f:
            assert f.getframerate()==48000 and f.getnchannels()==2 and f.getsampwidth()==2
            frames=f.getnframes();assert 3*48000<=frames<=120*48000
            pcm=array.array("h",f.readframes(frames))
        if sys.byteorder!="little":pcm.byteswap()
        assert max(abs(v) for v in pcm)>100 and max(abs(v) for v in pcm)<32767
        rows.append({"role":role,"title":title,"author":author,"source":"https://freesound.org/people/"+author+"/sounds/"+str(sid)+"/","license":"CC0-1.0","source_sha256":sha(src),"file":out.name,"sha256":sha(out),"seconds":frames/48000,"transform":"highpass 32Hz, -3dB, stereo PCM16 48kHz","art_approved":False})
    (dest/"manifest.json").write_text(json.dumps({"files":rows,"license":"CC0-1.0"},indent=2)+"\n")
    print("KINDRIA_A41_AUDIO_INTAKE_PASS recordings=3")
if __name__=="__main__":main()
