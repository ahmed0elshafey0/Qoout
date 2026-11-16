package com.example.dhikr_app;
import java.io.IOException;
import java.util.regex.*;
/** Validate the response before opening the partial APK for append. */
public final class UpdateTransferPolicy {
  public static long total(long offset, int status, String range, long length) throws IOException {
    if(offset==0) {
      if(status!=200)throw new IOException("Expected full response");
      return length<0?0:length;
    }
    if(status!=206 || range==null)throw new IOException("Expected partial response");
    Matcher m=Pattern.compile("bytes (\\d+)-(\\d+)/(\\d+)").matcher(range);
    if(!m.matches())throw new IOException("Invalid Content-Range");
    try {
      long first=Long.parseLong(m.group(1)),last=Long.parseLong(m.group(2)),total=Long.parseLong(m.group(3));
      if(first!=offset || last<first || total<=last || last!=total-1 || (length>=0 && length!=last-first+1))throw new IOException("Inconsistent range");
      return total;
    }catch(NumberFormatException e){throw new IOException("Invalid range numbers",e);}
  }
}
