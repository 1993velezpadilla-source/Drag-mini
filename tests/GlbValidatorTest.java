import java.io.*;import java.nio.*;import java.util.*;import com.hayuya.browser.GlbValidator;
public class GlbValidatorTest {
 static int tests;
 static byte[] glb(int type,byte[] body){return ByteBuffer.allocate(20+body.length).order(ByteOrder.LITTLE_ENDIAN).putInt(0x46546c67).putInt(2).putInt(20+body.length).putInt(body.length).putInt(type).put(body).array();}
 static void test(byte[] b,boolean good)throws Exception{boolean ok;try{GlbValidator.validate(new ByteArrayInputStream(b));ok=true;}catch(IOException e){ok=false;}if(ok!=good)throw new AssertionError("case "+tests);tests++;}
 static byte[] change(byte[] b,int offset,int value){byte[] c=b.clone();ByteBuffer.wrap(c).order(ByteOrder.LITTLE_ENDIAN).putInt(offset,value);return c;}
 public static void main(String[] args)throws Exception{byte[] a=glb(0x4e4f534a,"{\"asset\":{\"version\":\"2.0\"}}  ".getBytes(java.nio.charset.StandardCharsets.UTF_8));
 // use aligned JSON payload
 byte[] json="{\"asset\":{\"version\":\"2.0\"}}".getBytes(); byte[] aligned=Arrays.copyOf(json,(json.length+3)&~3); Arrays.fill(aligned,json.length,aligned.length,(byte)32);a=glb(0x4e4f534a,aligned);
 test(a,true); test(change(a,0,1),false);test(change(a,4,1),false);test(change(a,8,a.length+4),false);test(change(a,8,12),false);test(change(a,12,3),false);test(change(a,12,0),false);test(change(a,16,0),false);test(Arrays.copyOf(a,a.length-1),false);test(Arrays.copyOf(a,a.length+1),false);test(new byte[0],false);test("<html>Denied</html>".getBytes(),false);test(change(a,8,Integer.MAX_VALUE),false);
 byte[] b=Arrays.copyOf(a,a.length+12);ByteBuffer.wrap(b).order(ByteOrder.LITTLE_ENDIAN).putInt(8,b.length).position(a.length);ByteBuffer.wrap(b,a.length,12).order(ByteOrder.LITTLE_ENDIAN).putInt(4).putInt(0x004e4942).putInt(123);test(b,true);test(change(b,a.length+4,0x4e4f534a),false);System.out.println(tests+"/"+tests+" PASS");}
}
