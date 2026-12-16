// jettest.cs - list the OLE DB providers, then open an .mdb with Jet 4.0 and list its tables.
// Usage: jettest.exe [database.mdb]   Default: LookinBody's Settings.mdb (lists tables only, reads no records)
using System; using System.Data; using System.Data.OleDb;
class T { static void Main(string[] a) {
  Console.WriteLine("ptr=" + IntPtr.Size);
  try { var e = new OleDbEnumerator(); DataTable t = e.GetElements();
    foreach (DataRow r in t.Rows) Console.WriteLine("prov: " + r["SOURCES_NAME"] + " | " + r["SOURCES_DESCRIPTION"]);
  } catch (Exception ex) { Console.WriteLine("ENUM ERR: " + ex); }
  string db = a.Length > 0 ? a[0] : @"C:\InBody\LookinBody120\Database\Settings.mdb";
  try { using (var c = new OleDbConnection("Provider=Microsoft.Jet.OLEDB.4.0;Data Source=" + db)) { c.Open();
    Console.WriteLine("OPEN OK");
    foreach (DataRow r in c.GetSchema("Tables").Rows) Console.WriteLine("table: " + r["TABLE_NAME"]); } }
  catch (Exception ex) { Console.WriteLine("OPEN ERR: " + ex.GetType().Name + ": " + ex.Message); }
}}
