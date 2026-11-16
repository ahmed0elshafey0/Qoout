import com.example.dhikr_app.UpdateTransferPolicy;
public class UpdateTransferPolicyTest {
  static int checks;
  static void good(long offset,int code,String range,long length,long expected)throws Exception{
    if(UpdateTransferPolicy.total(offset,code,range,length)!=expected)throw new AssertionError();checks++;
  }
  static void bad(long offset,int code,String range,long length)throws Exception{
    try{UpdateTransferPolicy.total(offset,code,range,length);throw new AssertionError();}
    catch(java.io.IOException expected){checks++;}
  }
  public static void main(String[] args)throws Exception{
    good(0,200,null,100,100);good(0,200,null,-1,0);
    good(40,206,"bytes 40-99/100",60,100);
    bad(40,200,null,100);bad(40,206,null,60);
    bad(40,206,"bytes 0-59/100",60);
    bad(40,206,"bytes 40-80/100",41);
    bad(40,206,"bytes 40-99/100",59);
    bad(40,206,"bytes 40-99/*",60);
    bad(0,404,null,0);bad(0,206,"bytes 0-99/100",100);
    System.out.println(checks+" transfer-policy checks passed");
  }
}
