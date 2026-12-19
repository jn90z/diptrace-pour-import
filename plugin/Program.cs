using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Windows.Forms;
using Microsoft.VisualBasic.FileIO;

[assembly: AssemblyTitle("DipTrace Copper Pour Importer")]
[assembly: AssemblyVersion("1.5.0.3")]
[assembly: AssemblyFileVersion("1.5.0.3")]

namespace CopperPourImporter
{
    internal static class Program
    {
        private const string Name = "Copper Pour Importer";
        private enum ImporterOutcome { Cancelled = 0, Import = 10, Update = 11 }

        [STAThread]
        private static int Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            string workspace = null;
            string log = null;
            try
            {
                string runId = DateTime.UtcNow.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture) +
                    "-" + Guid.NewGuid().ToString("N");
                log = StartLog(runId);
                if (args.Length != 1 || !Path.IsPathRooted(args[0]) ||
                    !string.Equals(Path.GetFileName(args[0]), "plugin_exchange.xml", StringComparison.OrdinalIgnoreCase))
                    throw new ArgumentException("Launch Copper Pour Importer from the DipTrace PCB Layout Tools > Plugins menu.");

                workspace = Path.Combine(Path.GetTempPath(), "PourImporter-" + runId);
                Directory.CreateDirectory(workspace);
                var exchange = new Exchange(args[0], Path.Combine(workspace, "target.dipxml"));
                string merged = Path.Combine(workspace, "merged.dipxml");

                ImporterOutcome outcome;
                try { outcome = RunImporter(workspace); }
                finally { TryAppendEngineLogs(workspace, log); }
                if (outcome == ImporterOutcome.Cancelled)
                {
                    File.AppendAllText(log, "No import prepared." + Environment.NewLine);
                    return 0;
                }

                ImportPlan plan = outcome == ImporterOutcome.Update ? exchange.PrepareUpdate(merged) : exchange.Prepare(merged);
                if (plan.Pours.Count == 0)
                {
                    TryAppendLog(log, "No existing pour changes; exchange untouched.");
                    MessageBox.Show("No existing copper pours need to change. See the log for any unresolved assignments.", Name);
                    return 0;
                }
                var reviews = ReadReviews(merged + ".review.csv");
                using (var review = new ReviewForm(plan, reviews, log, () => exchange.Apply(plan)))
                {
                    if (review.ShowDialog() != DialogResult.OK)
                    {
                        File.AppendAllText(log, "Import cancelled before Apply." + Environment.NewLine);
                        return 0;
                    }
                }

                TryAppendLog(log, "Applied " + plan.Pours.Count + (plan.IsUpdate ? " existing pour updates" : " new copper pours") + " to the exchange.");
                return 0;
            }
            catch (Exception error)
            {
                TryAppendLog(log, error.ToString());
                MessageBox.Show(error.Message + (log == null ? "" : Environment.NewLine + log),
                    Name, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
            finally
            {
                if (workspace != null)
                {
                    try { Directory.Delete(workspace, true); }
                    catch (Exception error)
                    {
                        if (!(error is IOException || error is UnauthorizedAccessException)) throw;
                        TryAppendLog(log, "Temporary files could not be removed: " + error.Message);
                    }
                }
            }
        }

        private static ImporterOutcome RunImporter(string workspace)
        {
            string directory = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(directory, "Start-PourImporter.ps1");
            if (!File.Exists(script) || !File.Exists(Path.Combine(directory, "Merge-DipTracePours.ps1")))
                throw new FileNotFoundException("The installed plugin is missing its importer scripts.");
            string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            var start = new ProcessStartInfo
            {
                FileName = powershell,
                Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File " +
                    QuoteArgument(script) + " -PluginWorkspace " + QuoteArgument(workspace),
                WorkingDirectory = directory,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardError = true
            };

            using (var job = new ImporterJob())
            using (var process = Process.Start(start))
            {
                job.Add(process);
                string errors = process.StandardError.ReadToEnd();
                process.WaitForExit();
                if (process.ExitCode == (int)ImporterOutcome.Import || process.ExitCode == (int)ImporterOutcome.Update)
                    return (ImporterOutcome)process.ExitCode;
                if (process.ExitCode == 0 && string.IsNullOrWhiteSpace(errors))
                    return ImporterOutcome.Cancelled;
                throw new InvalidOperationException("The importer exited before preparing the patch. " + errors.Trim());
            }
        }

        internal static string QuoteArgument(string value)
        {
            // Always quote file paths using Windows CreateProcess argument rules.
            var argument = new StringBuilder("\"");
            int slashes = 0;
            foreach (char character in value)
            {
                if (character == '\\')
                {
                    slashes++;
                    continue;
                }
                argument.Append('\\', character == '"' ? slashes * 2 + 1 : slashes);
                argument.Append(character);
                slashes = 0;
            }
            argument.Append('\\', slashes * 2);
            return argument.Append('"').ToString();
        }

        private static string StartLog(string runId)
        {
            var locations = new[] { Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                Path.GetTempPath() };
            foreach (string location in locations.Where(location => !string.IsNullOrEmpty(location)))
            {
                try
                {
                    string folder = Path.Combine(location, "DipTrace", "PluginLogs");
                    Directory.CreateDirectory(folder);
                    string log = Path.Combine(folder, "CopperPourImporter-" + runId + ".log");
                    File.WriteAllText(log, Name + " " + Assembly.GetExecutingAssembly().GetName().Version +
                        Environment.NewLine);
                    return log;
                }
                catch (Exception error)
                {
                    if (!(error is IOException || error is UnauthorizedAccessException)) throw;
                    // Fall back to the user's temporary directory.
                }
            }
            throw new IOException("Could not create a local DipTrace plugin log.");
        }

        // Preserve diagnostics even when the child cannot complete its import.
        // A logging failure must not hide the original error or block a verified plan.
        private static void TryAppendEngineLogs(string workspace, string log)
        {
            try { AppendEngineLogs(workspace, log); }
            catch (IOException error) { TryAppendLog(log, "Could not collect engine logs: " + error.Message); }
            catch (UnauthorizedAccessException error) { TryAppendLog(log, "Could not collect engine logs: " + error.Message); }
        }

        private static void AppendEngineLogs(string workspace, string log)
        {
            using (var output = File.AppendText(log))
            {
                foreach (string file in Directory.GetFiles(workspace, "*.log").OrderBy(File.GetCreationTimeUtc))
                {
                    output.WriteLine(Path.GetFileName(file));
                    using (var input = File.OpenText(file))
                    {
                        string line;
                        while ((line = input.ReadLine()) != null)
                            output.WriteLine(line);
                    }
                }
            }
        }

        internal static void TryAppendLog(string log, string line)
        {
            if (log == null)
                return;
            try { File.AppendAllText(log, line + Environment.NewLine); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        private static Dictionary<int, string> ReadReviews(string file)
        {
            var reviews = new Dictionary<int, string>();
            if (!File.Exists(file))
                return reviews;
            using (var parser = new TextFieldParser(file))
            {
                parser.SetDelimiters(",");
                if (parser.EndOfData)
                    return reviews;
                string[] header = parser.ReadFields();
                int idColumn = Array.IndexOf(header, "PourId");
                int reasonColumn = Array.IndexOf(header, "Reason");
                if (idColumn < 0 || reasonColumn < 0)
                    throw new InvalidDataException("The engine review report has an invalid header.");
                while (!parser.EndOfData)
                {
                    string[] fields = parser.ReadFields();
                    int id;
                    if (fields.Length != header.Length ||
                        !int.TryParse(fields[idColumn], NumberStyles.Integer, CultureInfo.InvariantCulture, out id))
                        throw new InvalidDataException("The engine review report has an invalid pour row.");
                    reviews.Add(id, fields[reasonColumn]);
                }
            }
            return reviews;
        }
    }
}
