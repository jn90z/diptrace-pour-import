using System;
using System.IO;
using System.Collections.Generic;
using System.Globalization;

/// <summary>Discovers model-space entity layers without modifying the drawing.
/// This is a metadata reader, not a geometry converter.</summary>
public static class DxfLayerReader {
    /// <summary>Layer name and number of top-level model-space entities.</summary>
    public sealed class LayerInfo {
        public string Name { get; private set; }
        public int Count { get; private set; }
        internal LayerInfo(string name, int count) { Name = name; Count = count; }
    }

    /// <summary>Reads ASCII group-code pairs. Rejects malformed pairs and missing EOF.
    /// Excludes block definitions, paper-space entities and legacy polyline child records.</summary>
    public static LayerInfo[] Read(string path) {
        var counts = new Dictionary<string,int>(StringComparer.OrdinalIgnoreCase);
        bool entities = false, sectionPending = false, eof = false;
        string type = null, layer = "0";
        bool paper = false;
        Action flush = delegate {
            if (type != null && !paper && type != "VERTEX" && type != "SEQEND" && type != "ATTRIB") {
                int count;
                counts.TryGetValue(layer, out count);
                counts[layer] = checked(count + 1);
            }
            type = null; layer = "0"; paper = false;
        };
        using (var reader = new StreamReader(path, true)) {
            string codeLine;
            while ((codeLine = reader.ReadLine()) != null) {
                string value = reader.ReadLine();
                int code;
                if (value == null || !int.TryParse(codeLine.Trim(), NumberStyles.Integer,
                    CultureInfo.InvariantCulture, out code))
                    throw new FormatException("Invalid ASCII DXF group-code pair.");
                value = value.Trim();
                if (code == 999) continue;
                if (sectionPending) {
                    if (code != 2) throw new FormatException("Missing DXF section name.");
                    entities = value == "ENTITIES";
                    sectionPending = false;
                    continue;
                }
                if (code == 0) {
                    if (entities) flush();
                    if (value == "SECTION") { sectionPending = true; entities = false; }
                    else if (value == "ENDSEC") entities = false;
                    else if (value == "EOF") { eof = true; break; }
                    else if (entities) type = value;
                } else if (entities && type != null) {
                    if (code == 8) layer = value;
                    else if (code == 67 && value != "0") paper = true;
                    else if (code == 410 && !value.Equals("Model", StringComparison.OrdinalIgnoreCase)) paper = true;
                }
            }
        }
        if (!eof || entities || sectionPending) throw new FormatException("Incomplete DXF file.");
        var result = new List<LayerInfo>();
        foreach (var entry in counts) result.Add(new LayerInfo(entry.Key, entry.Value));
        result.Sort(delegate(LayerInfo a, LayerInfo b) { return StringComparer.OrdinalIgnoreCase.Compare(a.Name,b.Name); });
        return result.ToArray();
    }

    /// <summary>Suggests exactly one recognized pour layer; null requires manual selection.
    /// Never selects a layer merely because it contains the most entities.</summary>
    public static string Suggest(LayerInfo[] layers) {
        string match = null;
        foreach (LayerInfo layer in layers) {
            string key = layer.Name.Replace(" ", "").Replace("_", "").Replace("-", "").ToUpperInvariant();
            if (key != "POUR" && key != "POURS" && key != "COPPER" && key != "COPPERPOUR" && key != "COPPERPOURS") continue;
            if (match != null) return null;
            match = layer.Name;
        }
        return match;
    }
}
