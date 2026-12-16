// printtest.cs - list printers; with a name, print a test page to it.
// Usage: printtest.exe [printer [output-file]]     e.g. printtest.exe "InBody PDF"
using System;
using System.Drawing;
using System.Drawing.Printing;
using System.IO;

class PrintTest {
    static int Main(string[] a) {
        var log = Console.Out;
        log.WriteLine("Is64BitProcess=" + Environment.Is64BitProcess);
        log.WriteLine("InstalledPrinters:");
        foreach (string p in PrinterSettings.InstalledPrinters) {
            var ps = new PrinterSettings(); ps.PrinterName = p;
            log.WriteLine("  [" + p + "] valid=" + ps.IsValid + " color=" + ps.SupportsColor +
                " defaultPaper=" + ps.DefaultPageSettings.PaperSize.PaperName +
                " papers=" + ps.PaperSizes.Count);
        }
        var d = new PrinterSettings();
        log.WriteLine("Default printer: [" + d.PrinterName + "] IsDefault=" + d.IsDefaultPrinter + " valid=" + d.IsValid);
        if (a.Length < 1) return 0;

        string target = a[0];
        string toFile = a.Length > 1 ? a[1] : null;
        // Safety: only the virtual PDF printer is printed to directly; anything else must go to a file.
        if (target != "InBody PDF" && toFile == null) {
            log.WriteLine("REFUSING to print to a real printer without a file name"); return 3;
        }
        var doc = new PrintDocument();
        doc.DocumentName = "InBody print test";
        doc.PrinterSettings.PrinterName = target;
        if (!doc.PrinterSettings.IsValid) { log.WriteLine("Target printer not valid: " + target); return 2; }
        if (toFile != null) { doc.PrinterSettings.PrintToFile = true; doc.PrinterSettings.PrintFileName = toFile; }
        doc.PrintController = new StandardPrintController();
        doc.PrintPage += (s, e) => {
            var g = e.Graphics;
            var r = e.MarginBounds;
            g.DrawRectangle(Pens.Black, r);
            using (var f = new Font("Arial", 24, FontStyle.Bold))
                g.DrawString("InBody Wine print test", f, Brushes.Black, r.Left + 20, r.Top + 20);
            using (var f = new Font("Arial", 12))
                g.DrawString("Printer: " + target + "\nPage: " + e.PageSettings.PaperSize.PaperName +
                    "\nTime: " + DateTime.Now, f, Brushes.DarkBlue, r.Left + 20, r.Top + 80);
            g.FillEllipse(Brushes.Red, r.Left + 20, r.Top + 200, 200, 120);
            g.FillRectangle(Brushes.Green, r.Left + 260, r.Top + 200, 200, 120);
            using (var bmp = new Bitmap(120, 60)) {
                using (var bg = Graphics.FromImage(bmp)) { bg.Clear(Color.Yellow); bg.DrawLine(Pens.Blue, 0, 0, 120, 60); }
                g.DrawImage(bmp, r.Left + 20, r.Top + 360, 240, 120);
            }
            e.HasMorePages = false;
        };
        try { doc.Print(); log.WriteLine("Print() returned OK"); }
        catch (Exception ex) { log.WriteLine("Print failed: " + ex); return 1; }
        return 0;
    }
}
