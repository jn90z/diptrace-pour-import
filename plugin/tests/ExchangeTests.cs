using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using CopperPourImporter;

internal static class ExchangeTests
{
    private const string ExistingPour = "<CopperPour Id='0' Lay='0' NetId='0' Priority='7' Poured='Y' RegionsDone='Y'>" +
        "<Points><Point X='5' Y='5'/><Point X='6' Y='5'/><Point X='6' Y='6'/></Points></CopperPour>";

    private const string Board = "<Source Type='DipTrace-PCB' Version='5.3.5.1' Units='mm'>" +
        "<Library><PadStyle Name='S'><MainStack Shape='Rectangle' Width='0.2' Height='0.2'/></PadStyle>" +
        "<Pattern PatternStyle='P'><Pads><Pad Id='1' Side='Top' Style='S' X='0' Y='0'/></Pads></Pattern></Library>" +
        "<Board><CopperLayers><Lay Id='0'><Name>Top</Name></Lay><Lay Id='1'><Name>Bottom</Name></Lay></CopperLayers>" +
        "<BoardOutline><Points><Point X='0' Y='0'/><Point X='10' Y='0'/><Point X='10' Y='10'/><Point X='0' Y='10'/></Points></BoardOutline>" +
        "<Components><Component Id='0' PatternStyle='P' Side='Top' X='1.2' Y='1.5'><RefDes>D1</RefDes><Pads><Pad Id='1' NetId='0'/></Pads></Component>" +
        "<Component Id='1' PatternStyle='P' Side='Top' X='1.8' Y='1.5'><RefDes>D2</RefDes><Pads><Pad Id='1' NetId='0'/></Pads></Component></Components>" +
        "<Nets><Net Id='0'><Name>TEST_NET</Name></Net></Nets>" +
        "<Ratlines><Ratline Id='0' Comp1='0' Pad1='1' Comp2='1' Pad2='1' X1='1.2' Y1='1.5' X2='1.8' Y2='1.5'/></Ratlines>" +
        "<CopperPours>" + ExistingPour + "</CopperPours></Board></Source>";

    private const string Shapes = "<Source Type='DipTrace-PCB' Units='mm'><Board><Shapes>" +
        "<Shape Type='Polygon' Layer='Signal/Plane'><Points><Point X='1' Y='1'/><Point X='2' Y='1'/>" +
        "<Point X='2' Y='2'/><Point X='1' Y='2'/></Points></Shape>" +
        "<Shape Type='Polygon' Layer='Signal/Plane'><Points><Point X='3' Y='3'/><Point X='4' Y='3'/>" +
        "<Point X='4' Y='4'/><Point X='3' Y='4'/></Points></Shape></Shapes></Board></Source>";

    private static int Main(string[] args)
    {
        string workspace = Path.Combine(Path.GetTempPath(), "Copper Pour exchange " + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(workspace);
        try
        {
            string host = Path.Combine(workspace, "plugin_exchange.xml");
            string source = Path.Combine(workspace, "source.dipxml");
            string target = Path.Combine(workspace, "target.dipxml");
            string merged = Path.Combine(workspace, "merged.dipxml");
            string edited = Path.Combine(workspace, "edited.dipxml");
            File.WriteAllText(host, Board);
            File.WriteAllText(source, Shapes);
            DateTime timestamp = File.GetLastWriteTimeUtc(host);
            var exchange = new Exchange(host, target);
            string engine = Path.Combine(args.Single(), "Merge-DipTracePours.ps1");
            RunEngine(engine, target, source, merged, "-AnalyzeOnly");
            Assert(!File.Exists(merged), "Analyze Only must not stage an output");
            AssertUnchanged(host, timestamp);

            // Exercise the stable GUI's priority preview / approved replay contract.
            string preview = Path.Combine(workspace, "priority.json");
            string arrangement = Path.Combine(workspace, "approved.json");
            RunEngine(engine, target, source, merged, "-AnalyzeOnly", "-PriorityPreviewPath", preview);
            using (var json = System.Text.Json.JsonDocument.Parse(File.ReadAllText(preview)))
            {
                var data = json.RootElement;
                var ids = data.GetProperty("Pours").EnumerateArray()
                    .Where(p => p.GetProperty("Candidate").GetBoolean())
                    .Select(p => p.GetProperty("Id").GetString()).ToArray();
                Assert(ids.SequenceEqual(new[] { "1", "2" }), "Only appended pours in priority preview");
                File.WriteAllText(arrangement, System.Text.Json.JsonSerializer.Serialize(new {
                    SchemaVersion = 2, GeometryFingerprint = data.GetProperty("GeometryFingerprint").GetString(),
                    PourIds = ids
                }));
            }
            Assert(!File.Exists(merged), "Priority preview did not export");
            AssertUnchanged(host, timestamp);
            RunEngine(engine, target, source, merged, "-WriteReviewCsv", "-PriorityArrangementPath", arrangement);
            ImportPlan plan = exchange.Prepare(merged);
            Assert(plan.Pours.Select(pour => pour.Id).SequenceEqual(new[] { 1, 2 }), "Only appended pours were staged");
            Assert(plan.Pours[0].Layer == "Top" && plan.Pours[0].Priority == "100", "Layer and default priority");
            Assert(plan.Pours[0].HasNet && plan.Pours[0].Net == "TEST_NET", "Engine-assigned net resolves for preview");
            Assert(!plan.Pours[1].HasNet && plan.Pours[1].Net == "Unassigned", "Unresolved pour shown in preview");
            Assert(File.ReadAllText(merged + ".review.csv").Contains("\"HIGH\""), "Engine emitted an unresolved review row");
            AssertUnchanged(host, timestamp);
            AssertThrows(() => exchange.Prepare(target), "No appended records");
            AssertUnchanged(host, timestamp);

            RejectEdit(exchange, merged, edited, board => board.Element("Nets").Element("Net").Element("Name").Value = "Changed");
            RejectEdit(exchange, merged, edited, board => board.Element("CopperPours").Elements().First().SetAttributeValue("Poured", "N"));
            RejectEdit(exchange, merged, edited, board => LastPour(board).SetAttributeValue("Id", "0"));
            RejectEdit(exchange, merged, edited, board => LastPour(board).SetAttributeValue("Enabled", "N"));
            RejectEdit(exchange, merged, edited, board => LastPour(board).SetAttributeValue("NetId", "999"));
            RejectEdit(exchange, merged, edited, board => LastPour(board).SetAttributeValue("Lay", "999"));
            RejectEdit(exchange, merged, edited, board => LastPour(board).Element("Points").Element("Point").SetAttributeValue("X", "NaN"));
            AssertUnchanged(host, timestamp);

            // Native AutoCAD 2000 ASCII DXF on both outer copper faces.
            string dxf = Path.Combine(workspace, "source.dxf");
            File.WriteAllLines(dxf, new[] {"0","SECTION","2","HEADER","9","$ACADVER","1","AC1015","9","$INSUNITS","70","4",
                "0","ENDSEC","0","SECTION","2","ENTITIES","0","LWPOLYLINE","5","A1","8","POURS","90","4","70","1",
                "10","1","20","1","10","2","20","1","10","2","20","2","10","1","20","2","0","ENDSEC","0","EOF"});
            foreach (string side in new[] {"Top", "Bottom"})
            {
                string dxfOutput = Path.Combine(workspace, side + ".dipxml");
                RunEngine(engine, target, dxf, dxfOutput, "-DxfLayer", "POURS", "-DxfSide", side);
                ImportPlan dxfPlan = exchange.Prepare(dxfOutput);
                Assert(dxfPlan.Pours.Count == 1 && dxfPlan.Pours[0].Layer == side, "DXF import selected outer face");
                AssertUnchanged(host, timestamp);
            }

            // A competing edit with the same timestamp must be detected by its fingerprint.
            File.AppendAllText(host, " ");
            File.SetLastWriteTimeUtc(host, timestamp);
            AssertThrows(() => exchange.Apply(plan), "Stale exchange with identical timestamp");
            Assert(File.ReadAllText(host) == Board + " ", "Stale host file was protected");
            File.WriteAllText(host, Board);
            File.SetLastWriteTimeUtc(host, timestamp);
            AssertUnchanged(host, timestamp);
            exchange.Apply(plan);
            XDocument patch = XDocument.Load(host);
            Assert(File.GetLastWriteTimeUtc(host) != timestamp, "Apply must signal the host by timestamp");
            Assert((string)patch.Root.Attribute("Version") == "5.3.5.1", "Exchange metadata preserved");
            XElement patchBoard = patch.Root.Elements().Single();
            Assert(patchBoard.Name == "Board" && patchBoard.Elements().Single().Name == "CopperPours", "Narrow Edit payload");
            XElement[] additions = patchBoard.Element("CopperPours").Elements().ToArray();
            Assert(additions.Length == 2 && additions.All(pour =>
                pour.Attribute("Id") == null && (string)pour.Attribute("Selected") == "Y"), "Host allocates both IDs");
            Assert(additions.Select(pour => (string)pour.Attribute("NetId")).SequenceEqual(new[] { "0", "-1" }) &&
                additions.All(pour => (string)pour.Attribute("Lay") == "0"), "Destination references preserved");
            Assert(additions.All(pour => pour.Attribute("Poured") == null &&
                (string)pour.Attribute("RegionsDone") == "N"), "Repour required");
            Assert(!Directory.EnumerateFiles(workspace, ".copper-pours-*").Any(), "No stage files leaked");

            File.WriteAllText(edited, "<!DOCTYPE Source [<!ENTITY a 'blocked'>]><Source Type='DipTrace-PCB'><Board/></Source>");
            AssertThrows(() => exchange.Prepare(edited), "DTD is prohibited");
            Console.WriteLine("PASS: engine preview, contract, preservation, stale exchange and atomic Apply");
            return 0;
        }
        finally
        {
            Directory.Delete(workspace, true);
        }
    }

    private static void RunEngine(string engine, string target, string source, string merged, params string[] options)
    {
        var start = new ProcessStartInfo
        {
            FileName = OperatingSystem.IsWindows() ? "powershell.exe" : "pwsh",
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (string arg in new[] { "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", engine,
            "-TargetPath", target, "-SourcePath", source, "-OutputPath", merged }.Concat(options))
            start.ArgumentList.Add(arg);
        using (var process = Process.Start(start))
        {
            var output = process.StandardOutput.ReadToEndAsync();
            var errors = process.StandardError.ReadToEndAsync();
            process.WaitForExit();
            Assert(process.ExitCode == 0, output.Result + errors.Result);
        }
    }

    private static XElement LastPour(XElement board) => board.Element("CopperPours").Elements().Last();

    private static void RejectEdit(Exchange exchange, string merged, string edited, Action<XElement> change)
    {
        XDocument tampered = XDocument.Load(merged);
        change(tampered.Root.Element("Board"));
        tampered.Save(edited);
        AssertThrows(() => exchange.Prepare(edited), "Unsafe merged file was rejected");
    }

    private static void AssertUnchanged(string host, DateTime timestamp)
    {
        Assert(File.ReadAllBytes(host).SequenceEqual(Encoding.UTF8.GetBytes(Board)), "Exchange content unchanged");
        Assert(File.GetLastWriteTimeUtc(host) == timestamp, "Exchange timestamp unchanged");
    }

    private static void AssertThrows(Action action, string message)
    {
        try { action(); }
        catch (Exception error) when (error is IOException || error is InvalidDataException || error is System.Xml.XmlException)
        {
            return;
        }
        throw new InvalidOperationException(message);
    }

    private static void Assert(bool condition, string message)
    {
        if (!condition)
            throw new InvalidOperationException(message);
    }
}
