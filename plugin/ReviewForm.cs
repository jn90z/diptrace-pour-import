using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;

namespace CopperPourImporter
{
    internal sealed class ReviewForm : Form
    {
        public ReviewForm(ImportPlan plan, Dictionary<int, string> reviews, string log, Action apply)
        {
            Text = plan.IsUpdate ? "Review existing copper pour updates" : "Review additions to active PCB";
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(780, 410);
            MinimumSize = new Size(620, 310);
            AutoScaleMode = AutoScaleMode.Font;
            var layout = new TableLayoutPanel
            {
                Dock = DockStyle.Fill, Padding = new Padding(12), ColumnCount = 1, RowCount = 4
            };
            layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            Controls.Add(layout);
            var summary = new Label
            {
                AutoSize = true,
                Text = string.Format("{0} {1}   |   {2} need review or have no net",
                    plan.Pours.Count, plan.IsUpdate ? "existing pours affected" : "new pours",
                    plan.Pours.Count(pour => !pour.HasNet || reviews.ContainsKey(pour.Id))) +
                    (reviews.Keys.Any(id => !plan.Pours.Any(pour => pour.Id == id)) ? "   |   See log for unchanged flagged pours." : "")
            };
            layout.Controls.Add(summary, 0, 0);

            var rows = new List<ReviewRow>();
            foreach (NewPour pour in plan.Pours)
            {
                string reason;
                bool needsReview = reviews.TryGetValue(pour.Id, out reason);
                rows.Add(new ReviewRow
                {
                    Pour = pour.Id,
                    Net = plan.IsUpdate && pour.PreviousNet != pour.Net ? pour.PreviousNet + " → " + pour.Net : pour.Net,
                    Layer = pour.Layer,
                    Priority = plan.IsUpdate && pour.PreviousPriority != pour.Priority ? pour.PreviousPriority + " → " + pour.Priority : pour.Priority,
                    Status = !pour.HasNet ? "Unresolved" : needsReview ? "Needs review" : plan.IsUpdate ? (pour.FillOnly ? "Repour only" : "Update") : "Assigned",
                    Reason = reason ?? (pour.HasNet ? "" : "No net was selected.")
                });
            }

            var grid = new DataGridView
            {
                Dock = DockStyle.Fill, ReadOnly = true, AllowUserToAddRows = false,
                AllowUserToDeleteRows = false, RowHeadersVisible = false, MultiSelect = false,
                SelectionMode = DataGridViewSelectionMode.FullRowSelect,
                AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill,
                AutoGenerateColumns = false
            };
            foreach (var column in new[] {
                Column("Pour", 45), Column("Net", 100), Column("Layer", 85), Column("Priority", 55),
                Column("Status", 100), Column("Reason", 220) })
                grid.Columns.Add(column);
            grid.DataSource = rows;
            layout.Controls.Add(grid, 0, 1);
            var note = new Label
            {
                AutoSize = true,
                Text = plan.IsUpdate ? "Apply changes the listed existing pours. Repour affected layers, run DRC and save normally." :
                    "Apply adds these outlines to the active PCB. Repour, run DRC and save the project normally."
            };
            layout.Controls.Add(note, 0, 2);
            var buttons = new FlowLayoutPanel
            {
                AutoSize = true, Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft
            };
            layout.Controls.Add(buttons, 0, 3);
            var cancel = new Button { Name = "CancelImport", Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
            var commit = new Button { Name = "ApplyToBoard", Text = "Apply to active PCB", AutoSize = true };
            var openLog = new Button { Text = "Open log folder", AutoSize = true };
            buttons.Controls.Add(commit);
            buttons.Controls.Add(cancel);
            buttons.Controls.Add(openLog);
            CancelButton = cancel;
            ActiveControl = cancel;
            openLog.Click += (sender, eventArgs) =>
            {
                try { System.Diagnostics.Process.Start(System.IO.Path.GetDirectoryName(log)).Dispose(); }
                catch (Exception error)
                {
                    Program.TryAppendLog(log, error.Message);
                    MessageBox.Show(this, log, "Import log");
                }
            };
            commit.Click += (sender, eventArgs) =>
            {
                commit.Enabled = false;
                try
                {
                    apply();
                    DialogResult = DialogResult.OK;
                }
                catch (Exception error)
                {
                    Program.TryAppendLog(log, error.ToString());
                    MessageBox.Show(this, error.Message, "Apply failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    commit.Enabled = true;
                }
            };
        }

        private static DataGridViewTextBoxColumn Column(string name, int weight)
        {
            return new DataGridViewTextBoxColumn { HeaderText = name, DataPropertyName = name, FillWeight = weight };
        }

        private sealed class ReviewRow
        {
            public int Pour { get; set; }
            public string Net { get; set; }
            public string Layer { get; set; }
            public string Priority { get; set; }
            public string Status { get; set; }
            public string Reason { get; set; }
        }
    }
}
