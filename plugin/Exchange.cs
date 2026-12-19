using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Xml;
using System.Xml.Linq;

namespace CopperPourImporter
{
    internal sealed class NewPour
    {
        public int Id { get; set; }
        public string Net { get; set; }
        public string Layer { get; set; }
        public string Priority { get; set; }
        public bool HasNet { get; set; }
        public string PreviousNet { get; set; }
        public string PreviousPriority { get; set; }
        public bool FillOnly { get; set; }
    }

    internal sealed class ImportPlan
    {
        public XDocument Patch { get; set; }
        public List<NewPour> Pours { get; set; }
        public bool IsUpdate { get; set; }
    }

    internal sealed class Exchange
    {
        private readonly string path;
        private readonly DateTime timestamp;
        private readonly byte[] fingerprint;

        public string Snapshot { get; private set; }

        public Exchange(string path, string snapshot)
        {
            this.path = Path.GetFullPath(path);
            Snapshot = snapshot;
            using (var input = File.Open(this.path, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                timestamp = File.GetLastWriteTimeUtc(this.path);
                using (var copy = File.Open(snapshot, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                    input.CopyTo(copy);
            }
            fingerprint = Fingerprint(snapshot);
            ReadBoard(snapshot);
        }

        public ImportPlan Prepare(string mergedPath)
        {
            if (!fingerprint.SequenceEqual(Fingerprint(Snapshot)))
                throw new InvalidDataException("The engine changed the captured PCB snapshot.");
            XDocument original = ReadBoard(Snapshot);
            XDocument merged = ReadBoard(mergedPath);
            XElement originalBoard = original.Root.Element("Board");
            XElement mergedBoard = merged.Root.Element("Board");
            XElement oldContainer = GetPourContainer(originalBoard);
            XElement newContainer = GetPourContainer(mergedBoard);
            List<XElement> oldPours = PourRecords(oldContainer);
            List<XElement> mergedPours = PourRecords(newContainer);
            if (mergedPours.Count <= oldPours.Count)
                throw new InvalidDataException("The engine did not append any copper pours.");

            if (oldContainer != null)
            {
                if (!XNode.DeepEquals(new XElement("CopperPours", oldContainer.Attributes()),
                                      new XElement("CopperPours", newContainer.Attributes())))
                    throw new InvalidDataException("The engine changed copper-pour container metadata.");
                oldContainer.Remove();
            }
            newContainer.Remove();
            if (!XNode.DeepEquals(original.Root, merged.Root))
                throw new InvalidDataException("The engine changed existing non-pour PCB data.");
            for (int index = 0; index < oldPours.Count; index++)
            {
                if (!XNode.DeepEquals(oldPours[index], mergedPours[index]))
                    throw new InvalidDataException("The engine changed an existing copper pour.");
            }

            var nets = IndexNames(originalBoard.Element("Nets"), "Net");
            var layers = IndexNames(originalBoard.Element("CopperLayers"), "Lay");
            var patchPours = new XElement("CopperPours");
            var rows = new List<NewPour>();
            for (int index = oldPours.Count; index < mergedPours.Count; index++)
            {
                XElement pour = mergedPours[index];
                if (Id(pour, "Id") != index)
                    throw new InvalidDataException("The new pour IDs do not match the appended range.");
                int netId = Id(pour, "NetId");
                int layerId = Id(pour, "Lay");
                if (layerId < 0 || !layers.ContainsKey(layerId) ||
                    netId < -1 || (netId >= 0 && !nets.ContainsKey(netId)))
                    throw new InvalidDataException("A new pour refers to an unknown destination net or layer.");
                if ((string)pour.Attribute("Enabled") == "N")
                    throw new InvalidDataException("The source includes a disabled copper pour.");
                ValidateOutline(pour);

                var addition = new XElement(pour);
                addition.SetAttributeValue("Id", null);
                addition.SetAttributeValue("Selected", "Y");
                // DipTrace Edit imports invalidate changed fills. Return new outlines for repour.
                addition.SetAttributeValue("Poured", null);
                addition.SetAttributeValue("RegionsDone", "N");
                patchPours.Add(addition);
                rows.Add(new NewPour
                {
                    Id = index,
                    Net = netId == -1 ? "Unassigned" : nets[netId],
                    Layer = layers[layerId],
                    Priority = (string)pour.Attribute("Priority"),
                    HasNet = netId >= 0
                });
            }

            var patch = new XDocument(new XDeclaration("1.0", "utf-8", null),
                new XElement("Source", original.Root.Attributes(), new XElement("Board", patchPours)));
            return new ImportPlan { Patch = patch, Pours = rows };
        }

        // Edit mode overwrites a complete existing object by its ID.
        // Validate the engine's update independently before returning any selected objects.
        public ImportPlan PrepareUpdate(string mergedPath)
        {
            if (!fingerprint.SequenceEqual(Fingerprint(Snapshot)))
                throw new InvalidDataException("The engine changed the captured PCB snapshot.");
            XDocument original = ReadBoard(Snapshot);
            XDocument merged = ReadBoard(mergedPath);
            XElement originalBoard = original.Root.Element("Board");
            XElement mergedBoard = merged.Root.Element("Board");
            XElement oldContainer = GetPourContainer(originalBoard);
            XElement newContainer = GetPourContainer(mergedBoard);
            List<XElement> oldPours = PourRecords(oldContainer);
            List<XElement> newPours = PourRecords(newContainer);
            if (oldContainer == null || newContainer == null || oldPours.Count != newPours.Count)
                throw new InvalidDataException("An existing-pour update cannot add or remove pours.");
            if (!XNode.DeepEquals(new XElement("CopperPours", oldContainer.Attributes()),
                                  new XElement("CopperPours", newContainer.Attributes())))
                throw new InvalidDataException("The engine changed copper-pour container metadata.");

            // Packed board-wide fills have no documented selected-object edit contract.
            // Do not risk applying a partial cache deletion to the active board.
            if (!XNode.DeepEquals(originalBoard.Element("CopperPourFillsZ"), mergedBoard.Element("CopperPourFillsZ")))
                throw new InvalidDataException("The board uses a packed fill cache. Unpour the copper in DipTrace, then reopen the plugin.");
            oldContainer.Remove();
            newContainer.Remove();
            if (!XNode.DeepEquals(original.Root, merged.Root))
                throw new InvalidDataException("The engine changed existing non-pour PCB data.");

            var nets = IndexNames(originalBoard.Element("Nets"), "Net");
            var layers = IndexNames(originalBoard.Element("CopperLayers"), "Lay");
            var seen = new HashSet<int>();
            var changedLayers = new HashSet<int>();
            for (int i = 0; i < oldPours.Count; i++)
            {
                XElement before = oldPours[i], after = newPours[i];
                int id = Id(before, "Id");
                if (id < 0 || !seen.Add(id) || Id(after, "Id") != id)
                    throw new InvalidDataException("Existing pour IDs are invalid, duplicated, or reordered.");
                if (Id(before, "Lay") != Id(after, "Lay"))
                    throw new InvalidDataException("Existing copper layers cannot be changed.");
                if ((string)before.Attribute("Priority") != (string)after.Attribute("Priority") ||
                    (string)before.Attribute("NetId") != (string)after.Attribute("NetId"))
                    changedLayers.Add(Id(before, "Lay"));
            }

            var patchPours = new XElement("CopperPours");
            var rows = new List<NewPour>();
            for (int i = 0; i < oldPours.Count; i++)
            {
                XElement before = oldPours[i], after = newPours[i];
                int layerId = Id(before, "Lay");
                bool priorityChanged = (string)before.Attribute("Priority") != (string)after.Attribute("Priority");
                bool netChanged = (string)before.Attribute("NetId") != (string)after.Attribute("NetId");
                var expected = new XElement(before);
                if (priorityChanged)
                {
                    if (Id(after, "Priority") < 0)
                        throw new InvalidDataException("An updated priority is negative.");
                    expected.SetAttributeValue("Priority", (string)after.Attribute("Priority"));
                }
                if (netChanged)
                {
                    if (Id(after, "NetId") < 0) throw new InvalidDataException("Existing net assignment cannot be cleared by this update.");
                    expected.SetAttributeValue("NetId", (string)after.Attribute("NetId"));
                }

                // The stable engine invalidates every cached fill on an affected layer.
                if (changedLayers.Contains(layerId) &&
                    (expected.Elements().Any(IsFill) || (string)expected.Attribute("Poured") == "Y" ||
                     (string)expected.Attribute("RegionsDone") == "Y"))
                {
                    expected.SetAttributeValue("Poured", null);
                    expected.SetAttributeValue("RegionsDone", "N");
                    expected.Elements().Where(IsFill).Remove();
                }
                if (!XNode.DeepEquals(expected, after))
                    throw new InvalidDataException("An existing pour changed outside net, priority or affected-layer fill invalidation.");
                if (XNode.DeepEquals(before, after))
                    continue;
                if (originalBoard.Element("CopperPourFillsZ") != null)
                    throw new InvalidDataException("Unpour the copper in DipTrace before editing a board with packed fills.");
                if ((string)before.Attribute("Locked") == "Y" || (string)before.Attribute("Enabled") == "N")
                    throw new InvalidDataException("The update would modify a locked or disabled copper pour.");
                int netId = Id(after, "NetId");
                if (!layers.ContainsKey(layerId) || netId < -1 || (netId >= 0 && !nets.ContainsKey(netId)))
                    throw new InvalidDataException("An updated pour refers to an unknown net or layer.");
                ValidateOutline(after);
                var replacement = new XElement(after);
                replacement.SetAttributeValue("Selected", "Y");
                // Existing IDs are retained; only changed records are returned.
                patchPours.Add(replacement);
                int oldNet = Id(before, "NetId");
                rows.Add(new NewPour
                {
                    Id = Id(before, "Id"), Net = NetName(nets, netId), PreviousNet = NetName(nets, oldNet),
                    Layer = layers[layerId], Priority = (string)after.Attribute("Priority"),
                    PreviousPriority = (string)before.Attribute("Priority"),
                    HasNet = netId >= 0, FillOnly = !priorityChanged && !netChanged
                });
            }

            var patch = new XDocument(new XDeclaration("1.0", "utf-8", null),
                new XElement("Source", original.Root.Attributes(), new XElement("Board", patchPours)));
            return new ImportPlan { Patch = patch, Pours = rows, IsUpdate = true };
        }

        private static bool IsFill(XElement element)
        {
            return element.Name == "Lines" || element.Name == "Polygons" ||
                element.Name == "SpokeLine" || element.Name == "Regions";
        }

        private static string NetName(Dictionary<int, string> nets, int id)
        {
            string name;
            return id == -1 ? "Unassigned" : nets.TryGetValue(id, out name) ? name :
                "Unknown (" + id.ToString(CultureInfo.InvariantCulture) + ")";
        }

        public void Apply(ImportPlan plan)
        {
            if (plan.Pours.Count == 0) return;
            string stage = Path.Combine(Path.GetDirectoryName(path),
                ".copper-pours-" + Guid.NewGuid().ToString("N") + ".tmp");
            try
            {
                using (var output = File.Open(stage, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    using (var writer = XmlWriter.Create(output,
                        new XmlWriterSettings { Encoding = new UTF8Encoding(false), Indent = true }))
                        plan.Patch.Save(writer);
                    output.Flush(true);
                }
                if (!XNode.DeepEquals(plan.Patch.Root, ReadBoard(stage).Root))
                    throw new InvalidDataException("The staged exchange patch failed verification.");

                // DipTrace detects changes by timestamp. Allow for coarse filesystem resolution.
                if (Math.Abs((File.GetLastWriteTimeUtc(stage) - timestamp).TotalSeconds) < 2)
                    File.SetLastWriteTimeUtc(stage, timestamp.AddSeconds(2));
                if (File.GetLastWriteTimeUtc(stage) == timestamp)
                    throw new IOException("The staged exchange timestamp could not be changed.");
                if (File.GetLastWriteTimeUtc(path) != timestamp || !fingerprint.SequenceEqual(Fingerprint(path)))
                    throw new IOException("DipTrace's exchange file changed. Start the import again.");
                File.Replace(stage, path, null);
            }
            finally
            {
                if (File.Exists(stage))
                    File.Delete(stage);
            }
        }

        private static XDocument ReadBoard(string path)
        {
            var settings = new XmlReaderSettings {
                DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null, IgnoreWhitespace = true
            };
            using (var reader = XmlReader.Create(path, settings))
            {
                XDocument document = XDocument.Load(reader);
                XElement root = document.Root;
                if (root == null || root.Name != "Source" || (string)root.Attribute("Type") != "DipTrace-PCB" ||
                    root.Elements("Board").Count() != 1)
                    throw new InvalidDataException("Expected a DipTrace PCB XML exchange with one board.");
                return document;
            }
        }

        private static XElement GetPourContainer(XElement board)
        {
            if (board.Elements("CopperPours").Skip(1).Any())
                throw new InvalidDataException("The PCB XML has multiple copper-pour containers.");
            return board.Element("CopperPours");
        }

        private static List<XElement> PourRecords(XElement container)
        {
            if (container == null)
                return new List<XElement>();
            if (container.Elements().Any(node => node.Name != "CopperPour"))
                throw new InvalidDataException("The copper-pour container has an unsupported record.");
            return container.Elements("CopperPour").ToList();
        }

        private static Dictionary<int, string> IndexNames(XElement parent, string elementName)
        {
            var names = new Dictionary<int, string>();
            if (parent == null)
                return names;
            foreach (XElement entry in parent.Elements(elementName))
            {
                int id = Id(entry, "Id");
                if (id < 0 || names.ContainsKey(id))
                    throw new InvalidDataException("The active PCB has invalid or duplicate " + elementName + " IDs.");
                string name = (string)entry.Element("Name");
                names.Add(id, string.IsNullOrWhiteSpace(name) ? id.ToString(CultureInfo.InvariantCulture) : name);
            }
            return names;
        }

        private static int Id(XElement element, string name)
        {
            int value;
            if (!int.TryParse((string)element.Attribute(name), NumberStyles.Integer,
                CultureInfo.InvariantCulture, out value))
                throw new InvalidDataException("Invalid " + element.Name + " " + name + ".");
            return value;
        }

        private static void ValidateOutline(XElement pour)
        {
            XElement points = pour.Element("Points");
            if (points == null || points.Elements("Point").Count() < 3 ||
                pour.Elements("Points").Skip(1).Any() || points.Elements().Any(point => point.Name != "Point"))
                throw new InvalidDataException("A new copper pour has an invalid outline.");
            foreach (XElement point in points.Elements("Point"))
            {
                foreach (string axis in new[] { "X", "Y" })
                {
                    double value;
                    if (!double.TryParse((string)point.Attribute(axis), NumberStyles.Float,
                        CultureInfo.InvariantCulture, out value) || double.IsNaN(value) || double.IsInfinity(value))
                        throw new InvalidDataException("A new copper pour has a non-finite or invalid point.");
                }
            }
        }

        private static byte[] Fingerprint(string file)
        {
            using (var input = File.OpenRead(file))
            using (var sha = SHA256.Create())
                return sha.ComputeHash(input);
        }
    }
}
