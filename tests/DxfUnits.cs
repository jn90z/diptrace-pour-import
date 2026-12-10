using System;
using System.IO;
using System.Globalization;

/// <summary>Reads $INSUNITS from the ASCII DXF HEADER. Missing or zero
/// units require explicit user selection; unsupported units fail closed.</summary>
public static class DxfUnits {
    public static int Read(string path) {
        bool header=false,section=false,pending=false,found=false,eof=false;
        int units=0;
        using(var reader=new StreamReader(path)) {
            string line;
            while((line=reader.ReadLine())!=null) {
                string value=reader.ReadLine();
                int code;
                if(value==null||!int.TryParse(line.Trim(),NumberStyles.Integer,CultureInfo.InvariantCulture,out code))
                    throw new FormatException("Invalid DXF group pair.");
                value=value.Trim();
                if(pending) {
                    if(code!=70||!int.TryParse(value,NumberStyles.Integer,CultureInfo.InvariantCulture,out units)||units<0)
                        throw new FormatException("Invalid DXF INSUNITS.");
                    pending=false; found=true; continue;
                }
                if(section) {
                    if(code!=2) throw new FormatException("Invalid DXF section.");
                    header=value=="HEADER"; section=false; continue;
                }
                if(code==0) {
                    if(value=="SECTION") section=true;
                    if(value=="ENDSEC") header=false;
                    if(value=="EOF") { eof=true; break; }
                }
                if(header&&code==9&&value=="$INSUNITS") {
                    if(found) throw new FormatException("Duplicate DXF INSUNITS.");
                    pending=true;
                }
            }
        }
        if(!eof||pending||section) throw new FormatException("Incomplete DXF.");
        return units;
    }
    /// <summary>Returns physical inches per drawing unit. An explicit override
    /// is permitted only for unitless drawings or when matching declared units.</summary>
    public static double InchesPerUnit(int declared,int selected) {
        if(declared!=0&&selected!=0&&declared!=selected)
            throw new ArgumentException("Selected units conflict with declared DXF units.");
        switch(declared==0?selected:declared) {
            case 1:return 1.0;
            case 2:return 12.0;
            case 4:return 1.0/25.4;
            case 5:return 10.0/25.4;
            case 6:return 1000.0/25.4;
            case 8:return 0.000001;
            case 9:return 0.001;
            case 13:return 0.001/25.4;
            case 0:throw new ArgumentException("Unitless DXF requires explicit units.");
            default:throw new NotSupportedException("Unsupported DXF drawing units.");
        }
    }
}
