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
            TestExistingUpdate(engine, workspace);
            Console.WriteLine("PASS: engine preview, contract, preservation, stale exchange and atomic Apply");
            return 0;
        }
        finally
        {
            Directory.Delete(workspace, true);
        }
    }

    private static void TestExistingUpdate(string engine, string workspace)
    {
        string host = Path.Combine(workspace, "update-exchange.xml");
        string snapshot = Path.Combine(workspace, "update-target.dipxml");
        string result = Path.Combine(workspace, "update-result.dipxml");
        string tampered = Path.Combine(workspace, "update-tampered.dipxml");
        var board = XDocument.Parse(Board);
        board.Root.Element("Board").Element("Nets").Add(new XElement("Net", new XAttribute("Id", 1), new XElement("Name", "OTHER_NET")));
        var pours = board.Root.Element("Board").Element("CopperPours");
        XElement first = pours.Elements().Single();
        var second = new XElement(first);
        second.SetAttributeValue("Id", "5");
        second.SetAttributeValue("Priority", "101");
        var third = new XElement(first);
        third.SetAttributeValue("Id", "9");
        third.SetAttributeValue("Lay", "1");
        third.SetAttributeValue("Priority", "102");
        pours.Add(second, third);
        board.Save(host);
        byte[] original = File.ReadAllBytes(host);
        DateTime timestamp = File.GetLastWriteTimeUtc(host);
        var exchange = new Exchange(host, snapshot);
        RunEngine(engine, snapshot, null, result, "-UpdateExistingPours", "-DisableAutoAssignNet", "-PriorityStart", "100");
        ImportPlan plan = exchange.PrepareUpdate(result);
        Assert(plan.IsUpdate && plan.Pours.Select(p => p.Id).SequenceEqual(new[] { 0, 5 }), "Only affected layer records returned");
        Assert(plan.Pours[0].PreviousPriority == "7" && plan.Pours[0].Priority == "100" && plan.Pours[1].FillOnly, "Priority and fill-only changes distinguished");
        var patch = plan.Patch.Root.Element("Board").Element("CopperPours").Elements().ToArray();
        Assert(patch.All(p => (string)p.Attribute("Selected") == "Y" && p.Attribute("Poured") == null &&
            (string)p.Attribute("RegionsDone") == "N"), "Updates retain IDs and invalidate affected cached fills");
        Assert((string)patch[0].Attribute("Id") == "0" && (string)patch[1].Attribute("Id") == "5", "Sparse existing IDs preserved");
        Assert(XNode.DeepEquals(first.Element("Points"), patch[0].Element("Points")), "Outline unchanged");
        var netResult = XDocument.Load(result);
        netResult.Root.Element("Board").Element("CopperPours").Elements().First().SetAttributeValue("NetId", "1");
        netResult.Save(tampered);
        ImportPlan netPlan = exchange.PrepareUpdate(tampered);
        Assert(netPlan.Pours[0].PreviousNet == "TEST_NET" && netPlan.Pours[0].Net == "OTHER_NET", "Valid existing net change reviewed");
        ImportPlan noOp = exchange.PrepareUpdate(snapshot);
        Assert(noOp.Pours.Count == 0, "Unchanged update is a no-op");
        exchange.Apply(noOp);
        Assert(File.ReadAllBytes(host).SequenceEqual(original) && File.GetLastWriteTimeUtc(host) == timestamp, "Preview and no-op preserve exchange");

        Action<Action<XElement>> reject = change =>
        {
            var document = XDocument.Load(result);
            change(document.Root.Element("Board"));
            document.Save(tampered);
            AssertThrows(() => exchange.PrepareUpdate(tampered), "Unsafe existing-pour update rejected");
        };
        reject(b => b.Element("CopperPours").Elements().First().Element("Points").Elements().First().SetAttributeValue("X", "99"));
        reject(b => b.Element("CopperPours").Elements().First().SetAttributeValue("Lay", "1"));
        reject(b => b.Element("CopperPours").Elements().First().SetAttributeValue("NetId", "999"));
        reject(b => b.Element("CopperPours").Elements().First().SetAttributeValue("Enabled", "N"));
        reject(b => b.Element("CopperPours").Elements().First().SetAttributeValue("Id", "5"));
        reject(b => b.Element("CopperPours").Elements().Last().Remove());
        reject(b => b.Element("CopperPours").Elements().Last().SetAttributeValue("Poured", null));
        reject(b => b.Element("Nets").Elements().First().Element("Name").Value = "MODIFIED");

        string lockedHost = Path.Combine(workspace, "locked-update.xml");
        first.SetAttributeValue("Locked", "Y");
        board.Save(lockedHost);
        var lockedExchange = new Exchange(lockedHost, Path.Combine(workspace, "locked-snapshot.xml"));
        var lockedResult = XDocument.Load(result);
        lockedResult.Root.Element("Board").Element("CopperPours").Elements().First().SetAttributeValue("Locked", "Y");
        lockedResult.Save(tampered);
        AssertThrows(() => lockedExchange.PrepareUpdate(tampered), "Locked pour changes rejected");
        first.SetAttributeValue("Locked", null);

        string packedHost = Path.Combine(workspace, "packed-update.xml");
        board.Root.Element("Board").Add(new XElement("CopperPourFillsZ", "opaque"));
        board.Save(packedHost);
        var packedExchange = new Exchange(packedHost, Path.Combine(workspace, "packed-snapshot.xml"));
        AssertThrows(() => packedExchange.PrepareUpdate(result), "Unverified packed cache removal rejected");
        Assert(File.ReadAllBytes(host).SequenceEqual(original) && File.GetLastWriteTimeUtc(host) == timestamp, "Rejected plans preserve exchange");
        exchange.Apply(plan);
        var updated = XDocument.Load(host).Root.Element("Board");
        Assert(updated.Elements().Count() == 1 && updated.Element("CopperPours").Elements().Count() == 2,
            "Update sends only selected existing pours");
        Console.WriteLine("PASS: existing-pour update, sparse IDs, affected-layer fills, locked and packed-cache rejection, no-op");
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
        var baseArgs = new[] { "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", engine,
            "-TargetPath", target, "-OutputPath", merged };
        if (source != null) baseArgs = baseArgs.Concat(new[] { "-SourcePath", source }).ToArray();
        foreach (string arg in baseArgs.Concat(options))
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
