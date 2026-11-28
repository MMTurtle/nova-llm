// Character-level GRU language model: trainer, evaluator, sampler and Lua exporter.
// Build: csc /optimize+ /unsafe /out:gru.exe gru.cs
//   gru train <data.tsv> <model.bin> <hidden> <epochs> [lr]
//   gru eval  <model.bin> <data.tsv> [q]        (q = use 12-bit quantized weights)
//   gru gen   <model.bin> <k> <q> <temp> <n>
//   gru export <model.bin> <out.lua>
using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Collections.Generic;
using System.Diagnostics;

class Model {
    public int H, V; public string Vocab; public float[] P;
    public int oWx, oU, oB, oWo, oBo, N;
    public Model(int h, string vocab) {
        H = h; Vocab = vocab; V = vocab.Length;
        oWx = 0; oU = oWx + 3 * H * V; oB = oU + 3 * H * H; oWo = oB + 3 * H; oBo = oWo + V * H; N = oBo + V;
        P = new float[N];
    }
    public int Idx(char c) { int i = Vocab.IndexOf(c); return i < 0 ? Vocab.IndexOf(' ') : i; }
    public void Save(string path) {
        using (var bw = new BinaryWriter(File.Create(path))) {
            bw.Write(H); bw.Write(Vocab);
            foreach (var f in P) bw.Write(f);
        }
    }
    public static Model Load(string path) {
        using (var br = new BinaryReader(File.OpenRead(path))) {
            int h = br.ReadInt32(); string v = br.ReadString();
            var m = new Model(h, v);
            for (int i = 0; i < m.N; i++) m.P[i] = br.ReadSingle();
            return m;
        }
    }
}

class Work {
    public float[] hs, zs, rs, ns, rhs, ps, dh, dhn, drh, daz, dar, dan;
    public Work(int H, int V, int T) {
        hs = new float[(T + 1) * H]; zs = new float[T * H]; rs = new float[T * H]; ns = new float[T * H];
        rhs = new float[T * H]; ps = new float[T * V];
        dh = new float[H]; dhn = new float[H]; drh = new float[H]; daz = new float[H]; dar = new float[H]; dan = new float[H];
    }
}

class Item { public int[] S; public int LossFrom; public string K, Q, A; }

static class Program {
    static string Prompt(string k, string q) { return "k: " + k + "\nq: " + q + "\na: "; }

    static List<Item> LoadData(string path, Model m) {
        var items = new List<Item>();
        foreach (var line in File.ReadAllLines(path)) {
            var p = line.Split('\t');
            if (p.Length < 3) continue;
            string pre = Prompt(p[0], p[1]);
            string all = pre + p[2] + "\n";
            var it = new Item { K = p[0], Q = p[1], A = p[2], LossFrom = pre.Length };
            it.S = all.Select(ch => m.Idx(ch)).ToArray();
            items.Add(it);
        }
        return items;
    }

    static string BuildVocab(string path) {
        var set = new SortedSet<char>();
        foreach (var line in File.ReadAllLines(path)) foreach (var ch in line) if (ch != '\t') set.Add(ch);
        foreach (var ch in "kqa: \n") set.Add(ch);
        return new string(set.ToArray());
    }

    // forward (and backward if G != null) over one sequence; returns summed loss
    static unsafe double Seq(Model m, float[] Garr, int[] s, int lossFrom, Work w, out int cnt) {
        int H = m.H, V = m.V, T = s.Length - 1, H3 = 3 * H;
        double loss = 0; cnt = 0;
        fixed (float* P = m.P, hs = w.hs, zs = w.zs, rs = w.rs, ns = w.ns, rhs = w.rhs, ps = w.ps,
               dh = w.dh, dhn = w.dhn, drh = w.drh, daz = w.daz, dar = w.dar, dan = w.dan) {
            float* U = P + m.oU; float* bb = P + m.oB; float* Wo = P + m.oWo; float* bo = P + m.oBo;
            for (int j = 0; j < H; j++) hs[j] = 0;
            for (int t = 0; t < T; t++) {
                float* hp = hs + t * H; float* hn = hs + (t + 1) * H;
                float* z_ = zs + t * H; float* r_ = rs + t * H; float* n_ = ns + t * H; float* rh = rhs + t * H;
                float* wx = P + m.oWx + s[t] * H3;
                for (int i = 0; i < H; i++) {
                    float* ru = U + i * H; float* rr = U + (H + i) * H;
                    float az = wx[i] + bb[i], ar = wx[H + i] + bb[H + i];
                    for (int j = 0; j < H; j++) { float hj = hp[j]; az += ru[j] * hj; ar += rr[j] * hj; }
                    float z = 1f / (1f + (float)Math.Exp(-az)), r = 1f / (1f + (float)Math.Exp(-ar));
                    z_[i] = z; r_[i] = r; rh[i] = r * hp[i];
                }
                for (int i = 0; i < H; i++) {
                    float* rn = U + (2 * H + i) * H;
                    float an = wx[2 * H + i] + bb[2 * H + i];
                    for (int j = 0; j < H; j++) an += rn[j] * rh[j];
                    float n = (float)Math.Tanh(an), z = z_[i];
                    n_[i] = n;
                    hn[i] = (1 - z) * n + z * hp[i];
                }
                if (t + 1 >= lossFrom) {
                    float* p = ps + t * V; float mx = float.MinValue;
                    for (int v = 0; v < V; v++) {
                        float a = bo[v]; float* ro = Wo + v * H;
                        for (int j = 0; j < H; j++) a += ro[j] * hn[j];
                        p[v] = a; if (a > mx) mx = a;
                    }
                    double sum = 0;
                    for (int v = 0; v < V; v++) { float e = (float)Math.Exp(p[v] - mx); p[v] = e; sum += e; }
                    float inv = (float)(1.0 / sum);
                    for (int v = 0; v < V; v++) p[v] *= inv;
                    loss -= Math.Log(Math.Max(p[s[t + 1]], 1e-12f)); cnt++;
                }
            }
            if (Garr == null) return loss;
            fixed (float* G = Garr) {
                float* gU = G + m.oU; float* gb = G + m.oB; float* gWo = G + m.oWo; float* gbo = G + m.oBo;
                for (int j = 0; j < H; j++) dhn[j] = 0;
                for (int t = T - 1; t >= 0; t--) {
                    float* hp = hs + t * H; float* hn = hs + (t + 1) * H;
                    float* z_ = zs + t * H; float* r_ = rs + t * H; float* n_ = ns + t * H; float* rh = rhs + t * H;
                    float* gwx = G + m.oWx + s[t] * H3;
                    for (int j = 0; j < H; j++) dh[j] = dhn[j];
                    if (t + 1 >= lossFrom) {
                        float* p = ps + t * V; int y = s[t + 1];
                        for (int v = 0; v < V; v++) {
                            float d = p[v] - (v == y ? 1f : 0f);
                            gbo[v] += d; float* ro = Wo + v * H; float* gro = gWo + v * H;
                            for (int j = 0; j < H; j++) { gro[j] += d * hn[j]; dh[j] += ro[j] * d; }
                        }
                    }
                    for (int i = 0; i < H; i++) {
                        float z = z_[i], n = n_[i], d = dh[i];
                        dan[i] = d * (1 - z) * (1 - n * n);
                        daz[i] = d * (hp[i] - n) * z * (1 - z);
                        dhn[i] = d * z;
                        drh[i] = 0;
                    }
                    for (int i = 0; i < H; i++) {
                        float da = dan[i]; float* rn = U + (2 * H + i) * H; float* grn = gU + (2 * H + i) * H;
                        gwx[2 * H + i] += da; gb[2 * H + i] += da;
                        for (int j = 0; j < H; j++) { grn[j] += da * rh[j]; drh[j] += rn[j] * da; }
                    }
                    for (int i = 0; i < H; i++) {
                        float r = r_[i];
                        float dr = drh[i] * hp[i];
                        dhn[i] += drh[i] * r;
                        dar[i] = dr * r * (1 - r);
                    }
                    for (int i = 0; i < H; i++) {
                        float dz = daz[i], dr = dar[i];
                        float* ru = U + i * H; float* rr = U + (H + i) * H;
                        float* gru = gU + i * H; float* grr = gU + (H + i) * H;
                        gwx[i] += dz; gb[i] += dz; gwx[H + i] += dr; gb[H + i] += dr;
                        for (int j = 0; j < H; j++) {
                            float hj = hp[j];
                            gru[j] += dz * hj; grr[j] += dr * hj;
                            dhn[j] += ru[j] * dz + rr[j] * dr;
                        }
                    }
                }
            }
        }
        return loss;
    }

    static void Train(string data, string outPath, int H, int epochs, float lr0) {
        string vocab = BuildVocab(data);
        Model m;
        if (File.Exists(outPath)) { m = Model.Load(outPath); Console.WriteLine("resuming " + outPath); }
        else {
            m = new Model(H, vocab);
            var rnd0 = new Random(1);
            float su = (float)(1.0 / Math.Sqrt(H));
            for (int i = 0; i < m.N; i++) {
                float u = (float)(rnd0.NextDouble() * 2 - 1);
                if (i < m.oU) m.P[i] = u * 0.3f;
                else if (i < m.oB) m.P[i] = u * su;
                else if (i < m.oWo) m.P[i] = 0;
                else if (i < m.oBo) m.P[i] = u * su;
                else m.P[i] = 0;
            }
        }
        var items = LoadData(data, m);
        int maxT = items.Max(it => it.S.Length);
        int W = Environment.ProcessorCount, B = 16;
        Console.WriteLine(string.Format("vocab {0}, hidden {1}, params {2}, items {3}, maxlen {4}, threads {5}", m.V, m.H, m.N, items.Count, maxT, W));
        var works = Enumerable.Range(0, W).Select(_ => new Work(m.H, m.V, maxT)).ToArray();
        var Gs = Enumerable.Range(0, W).Select(_ => new float[m.N]).ToArray();
        var G = new float[m.N]; var M1 = new float[m.N]; var M2 = new float[m.N];
        var rnd = new Random(7);
        int step = 0, totalSteps = epochs * ((items.Count + B - 1) / B);
        var idx = Enumerable.Range(0, items.Count).ToArray();
        var losses = new double[W]; var counts = new int[W];
        var sw = Stopwatch.StartNew();
        for (int ep = 1; ep <= epochs; ep++) {
            for (int i = idx.Length - 1; i > 0; i--) { int j = rnd.Next(i + 1); int tmp = idx[i]; idx[i] = idx[j]; idx[j] = tmp; }
            double epLoss = 0; long epCnt = 0;
            for (int bs = 0; bs < idx.Length; bs += B) {
                int nb = Math.Min(B, idx.Length - bs);
                Parallel.For(0, W, wi => {
                    var g = Gs[wi]; Array.Clear(g, 0, g.Length);
                    double L = 0; int C = 0;
                    for (int k = wi; k < nb; k += W) {
                        int cnt; var it = items[idx[bs + k]];
                        L += Seq(m, g, it.S, it.LossFrom, works[wi], out cnt); C += cnt;
                    }
                    losses[wi] = L; counts[wi] = C;
                });
                int tot = counts.Sum(); epLoss += losses.Sum(); epCnt += tot;
                double norm = 0;
                for (int i = 0; i < m.N; i++) {
                    float s = 0; for (int wi = 0; wi < W; wi++) s += Gs[wi][i];
                    s /= tot; G[i] = s; norm += s * s;
                }
                norm = Math.Sqrt(norm);
                float clip = norm > 1.0 ? (float)(1.0 / norm) : 1f;
                step++;
                double prog = (double)step / totalSteps;
                float lr = (float)(lr0 * Math.Max(0.03, 0.5 * (1 + Math.Cos(Math.PI * prog))));
                float b1 = 0.9f, b2 = 0.999f;
                float c1 = (float)(1 - Math.Pow(b1, step)), c2 = (float)(1 - Math.Pow(b2, step));
                for (int i = 0; i < m.N; i++) {
                    float gi = G[i] * clip;
                    M1[i] = b1 * M1[i] + (1 - b1) * gi;
                    M2[i] = b2 * M2[i] + (1 - b2) * gi * gi;
                    m.P[i] -= lr * (M1[i] / c1) / ((float)Math.Sqrt(M2[i] / c2) + 1e-8f);
                }
            }
            Console.WriteLine(string.Format("epoch {0}/{1} loss {2:F4} ({3:F0}s)", ep, epochs, epLoss / epCnt, sw.Elapsed.TotalSeconds));
            if (ep % 5 == 0 || ep == epochs) m.Save(outPath);
        }
    }

    // ---- inference ----
    static void Step(Model m, float[] h, float[] hn, float[] tmpz, float[] tmpr, int c) {
        int H = m.H, H3 = 3 * H, wx = m.oWx + c * H3; var P = m.P;
        for (int i = 0; i < H; i++) {
            int ru = m.oU + i * H, rr = m.oU + (H + i) * H;
            float az = P[wx + i] + P[m.oB + i], ar = P[wx + H + i] + P[m.oB + H + i];
            for (int j = 0; j < H; j++) { az += P[ru + j] * h[j]; ar += P[rr + j] * h[j]; }
            tmpz[i] = 1f / (1f + (float)Math.Exp(-az));
            tmpr[i] = 1f / (1f + (float)Math.Exp(-ar)) * h[i];
        }
        for (int i = 0; i < H; i++) {
            int rn = m.oU + (2 * H + i) * H;
            float an = P[wx + 2 * H + i] + P[m.oB + 2 * H + i];
            for (int j = 0; j < H; j++) an += P[rn + j] * tmpr[j];
            float n = (float)Math.Tanh(an);
            hn[i] = (1 - tmpz[i]) * n + tmpz[i] * h[i];
        }
    }

    static string Generate(Model m, string k, string q, double temp, Random rnd, int maxLen) {
        int H = m.H; var h = new float[H]; var hn = new float[H]; var tz = new float[H]; var tr = new float[H];
        var logits = new double[m.V];
        string pre = Prompt(k, q);
        foreach (var ch in pre) { Step(m, h, hn, tz, tr, m.Idx(ch)); var t = h; h = hn; hn = t; }
        var sb = new StringBuilder();
        for (int n = 0; n < maxLen; n++) {
            double mx = double.MinValue;
            for (int v = 0; v < m.V; v++) {
                double a = m.P[m.oBo + v]; int ro = m.oWo + v * H;
                for (int j = 0; j < H; j++) a += m.P[ro + j] * h[j];
                logits[v] = a; if (a > mx) mx = a;
            }
            int pick = 0;
            if (temp <= 0) { for (int v = 1; v < m.V; v++) if (logits[v] > logits[pick]) pick = v; }
            else {
                double sum = 0; for (int v = 0; v < m.V; v++) { logits[v] = Math.Exp((logits[v] - mx) / temp); sum += logits[v]; }
                double r = rnd.NextDouble() * sum;
                for (pick = 0; pick < m.V - 1; pick++) { r -= logits[pick]; if (r <= 0) break; }
            }
            char ch = m.Vocab[pick];
            if (ch == '\n') break;
            sb.Append(ch);
            Step(m, h, hn, tz, tr, pick); var t2 = h; h = hn; hn = t2;
        }
        return sb.ToString();
    }

    static int Lev(string a, string b) {
        var prev = new int[b.Length + 1]; var cur = new int[b.Length + 1];
        for (int j = 0; j <= b.Length; j++) prev[j] = j;
        for (int i = 1; i <= a.Length; i++) {
            cur[0] = i;
            for (int j = 1; j <= b.Length; j++) cur[j] = Math.Min(Math.Min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
            var t = prev; prev = cur; cur = t;
        }
        return prev[b.Length];
    }

    // 12-bit quantization per tensor, same scheme as the Lua decoder
    static int[] Bounds(Model m) { return new[] { m.oWx, m.oU, m.oB, m.oWo, m.oBo, m.N }; }
    static float[] Scales(Model m) {
        var b = Bounds(m); var s = new float[5];
        for (int t = 0; t < 5; t++) { float mx = 1e-8f; for (int i = b[t]; i < b[t + 1]; i++) mx = Math.Max(mx, Math.Abs(m.P[i])); s[t] = mx / 2047f; }
        return s;
    }
    static int Q(float x, float s) { int q = (int)Math.Round(x / s) + 2048; return Math.Max(0, Math.Min(4095, q)); }
    static void Quantize(Model m) {
        var b = Bounds(m); var s = Scales(m);
        for (int t = 0; t < 5; t++) for (int i = b[t]; i < b[t + 1]; i++) m.P[i] = (Q(m.P[i], s[t]) - 2048) * s[t];
    }

    const string B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

    static void Export(Model m, string outPath) {
        var b = Bounds(m); var s = Scales(m);
        var sb = new StringBuilder();
        sb.Append("local NET_H = ").Append(m.H).Append("\n");
        sb.Append("local NET_VOCAB = {").Append(string.Join(",", m.Vocab.Select(ch => ((int)ch).ToString()))).Append("}\n");
        sb.Append("local NET_SCALES = {").Append(string.Join(",", s.Select(x => x.ToString("R", System.Globalization.CultureInfo.InvariantCulture)))).Append("}\n");
        sb.Append("local NET_SIZES = {").Append(string.Join(",", Enumerable.Range(0, 5).Select(t => (b[t + 1] - b[t]).ToString()))).Append("}\n");
        sb.Append("local NET_W = [==[");
        int col = 0;
        for (int t = 0; t < 5; t++) for (int i = b[t]; i < b[t + 1]; i++) {
            int q = Q(m.P[i], s[t]);
            sb.Append(B64[q >> 6]).Append(B64[q & 63]);
            col += 2; if (col >= 200) { sb.Append('\n'); col = 0; }
        }
        sb.Append("]==]\n");
        File.WriteAllText(outPath, sb.ToString());
        Console.WriteLine("exported " + m.N + " weights, " + new FileInfo(outPath).Length + " bytes");
    }

    // ---- 8-bit format for the calculator ----
    // Every weight matrix is cut into segments of H weights (input projection: one per character
    // and gate; U: one per row; output: one per character). Each segment has its own scale and
    // 8-bit codes 1..255 with 128 = zero, so the calculator can keep it as a 1-byte-per-weight
    // string. Biases stay 12-bit per tensor.
    static int[] SegStarts(Model m) {
        int H = m.H, V = m.V; var st = new List<int>();
        for (int c = 0; c < V; c++) for (int g = 0; g < 3; g++) st.Add(m.oWx + c * 3 * H + g * H);
        for (int i = 0; i < 3 * H; i++) st.Add(m.oU + i * H);
        for (int v = 0; v < V; v++) st.Add(m.oWo + v * H);
        return st.ToArray();
    }
    static double[] SegScales(Model m) {
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        var st = SegStarts(m); var s = new double[st.Length];
        for (int k = 0; k < st.Length; k++) {
            double mx = 1e-8; for (int j = 0; j < m.H; j++) mx = Math.Max(mx, Math.Abs(m.P[st[k] + j]));
            s[k] = double.Parse((mx / 127.0).ToString("G7", ci), ci);   // the exact value written to Lua
        }
        return s;
    }
    static int Q8(double x, double s) { int q = (int)Math.Round(x / s) + 128; return Math.Max(1, Math.Min(255, q)); }
    static void Quantize8(Model m) {
        var st = SegStarts(m); var ss = SegScales(m); var s = Scales(m);
        for (int k = 0; k < st.Length; k++) for (int j = 0; j < m.H; j++) { int i = st[k] + j; m.P[i] = (float)((Q8(m.P[i], ss[k]) - 128) * ss[k]); }
        for (int i = m.oB; i < m.oWo; i++) m.P[i] = (Q(m.P[i], s[2]) - 2048) * s[2];
        for (int i = m.oBo; i < m.N; i++) m.P[i] = (Q(m.P[i], s[4]) - 2048) * s[4];
    }
    static void Export8(Model m, string outPath) {
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        var b = Bounds(m); var s = Scales(m); var st = SegStarts(m); var ss = SegScales(m);
        var codes = new List<int>();
        for (int k = 0; k < st.Length; k++) for (int j = 0; j < m.H; j++) codes.Add(Q8(m.P[st[k] + j], ss[k]));
        while (codes.Count % 3 != 0) codes.Add(128);
        var sb = new StringBuilder();
        sb.Append("local NET_H = ").Append(m.H).Append("\n");
        sb.Append("local NET_VOCAB = {").Append(string.Join(",", m.Vocab.Select(ch => ((int)ch).ToString()))).Append("}\n");
        sb.Append("local NET_SIZES = {").Append(string.Join(",", Enumerable.Range(0, 5).Select(t => (b[t + 1] - b[t]).ToString()))).Append("}\n");
        sb.Append("local NET_BSCALES = {").Append(s[2].ToString("R", ci)).Append(",").Append(s[4].ToString("R", ci)).Append("}\n");
        sb.Append("local NET_SS = {").Append(string.Join(",", ss.Select(x => x.ToString("G7", ci)))).Append("}\n");
        sb.Append("local NET_W8 = [==[");
        for (int i = 0; i < codes.Count; i += 3) {
            int n = (codes[i] << 16) | (codes[i + 1] << 8) | codes[i + 2];
            sb.Append(B64[(n >> 18) & 63]).Append(B64[(n >> 12) & 63]).Append(B64[(n >> 6) & 63]).Append(B64[n & 63]);
        }
        sb.Append("]==]\nlocal NET_B = [==[");
        for (int i = m.oB; i < m.oWo; i++) { int q = Q(m.P[i], s[2]); sb.Append(B64[q >> 6]).Append(B64[q & 63]); }
        for (int i = m.oBo; i < m.N; i++) { int q = Q(m.P[i], s[4]); sb.Append(B64[q >> 6]).Append(B64[q & 63]); }
        sb.Append("]==]\n");
        File.WriteAllText(outPath, sb.ToString());
        Console.WriteLine("exported " + m.N + " weights as 8-bit (" + st.Length + " segments), " + new FileInfo(outPath).Length + " bytes");
    }

    // Decodes an Export8 file exactly like the calculator's loader (segments as byte strings,
    // biases 12-bit) and runs the calculator's step math (sum of code*h minus 128*sum h, then
    // scale), then compares greedy answers with the C# model using the same quantized weights.
    static void LuaCheck8(string netLua, string modelBin, string data) {
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        var R = new Func<string, string>(pat => System.Text.RegularExpressions.Regex.Match(File.ReadAllText(netLua), pat, System.Text.RegularExpressions.RegexOptions.Singleline).Groups[1].Value);
        int H = int.Parse(R(@"NET_H = (\d+)"));
        var vocab = R(@"NET_VOCAB = \{([^}]*)\}").Split(',').Select(int.Parse).ToArray();
        var bs = R(@"NET_BSCALES = \{([^}]*)\}").Split(',').Select(x => double.Parse(x, ci)).ToArray();
        var ss = R(@"NET_SS = \{([^}]*)\}").Split(',').Select(x => double.Parse(x, ci)).ToArray();
        string W = new string(R(@"NET_W8 = \[==\[(.*?)\]==\]").Where(ch => !char.IsWhiteSpace(ch)).ToArray());
        string Bt = new string(R(@"NET_B = \[==\[(.*?)\]==\]").Where(ch => !char.IsWhiteSpace(ch)).ToArray());
        int V = vocab.Length, NS = 4 * V + 3 * H;
        if (ss.Length != NS) throw new Exception("segment scale count " + ss.Length + " != " + NS);
        // base64 -> bytes, 4 chars -> 3 codes (Lua: n = d1*262144 + d2*4096 + d3*64 + d4)
        var codes = new List<int>();
        for (int i = 0; i < W.Length; i += 4) {
            int n = B64.IndexOf(W[i]) * 262144 + B64.IndexOf(W[i + 1]) * 4096 + B64.IndexOf(W[i + 2]) * 64 + B64.IndexOf(W[i + 3]);
            codes.Add(n / 65536); codes.Add((n / 256) % 256); codes.Add(n % 256);
        }
        var seg = new int[NS][];
        for (int k = 0; k < NS; k++) { seg[k] = new int[H]; for (int j = 0; j < H; j++) seg[k][j] = codes[k * H + j]; }
        var bias = new double[3 * H + V];
        for (int i = 0; i < bias.Length; i++) { int q = B64.IndexOf(Bt[2 * i]) * 64 + B64.IndexOf(Bt[2 * i + 1]); bias[i] = (q - 2048) * (i < 3 * H ? bs[0] : bs[1]); }
        Console.WriteLine("decoded " + NS + " segments (" + (NS * H) + " weights) + " + bias.Length + " biases; codes in string: " + codes.Count);
        int oU = 3 * V, oWo = 3 * V + 3 * H;
        var vidx = new Dictionary<int, int>(); for (int i = 0; i < V; i++) vidx[vocab[i]] = i;
        Func<int[], double[], double> dot = (cd, x) => { double d = 0; for (int j = 0; j < H; j++) d += cd[j] * x[j]; return d; };

        var m = Model.Load(modelBin); Quantize8(m);
        var items = LoadRows(data, m).Select(r => new Item { K = r.K, Q = r.Qs[0], A = r.A }).ToList();
        var seen = new HashSet<string>(); int cnt = 0, same = 0; var rnd = new Random(1);
        foreach (var it in items) {
            if (!seen.Add(it.K)) continue;
            if (cnt >= 25) break;
            var h = new double[H]; var hn = new double[H]; var Z = new double[H]; var RH = new double[H];
            var PZ = new double[H]; var PR = new double[H]; var PN = new double[H];
            Action<int> step = c => {
                // input projection for character c (segments 3c, 3c+1, 3c+2) plus biases
                for (int i = 0; i < H; i++) {
                    PZ[i] = (seg[3 * c][i] - 128) * ss[3 * c] + bias[i];
                    PR[i] = (seg[3 * c + 1][i] - 128) * ss[3 * c + 1] + bias[H + i];
                    PN[i] = (seg[3 * c + 2][i] - 128) * ss[3 * c + 2] + bias[2 * H + i];
                }
                double S = 0; for (int j = 0; j < H; j++) S += h[j];
                for (int i = 0; i < H; i++) {
                    double az = PZ[i] + ss[oU + i] * (dot(seg[oU + i], h) - 128 * S);
                    double ar = PR[i] + ss[oU + H + i] * (dot(seg[oU + H + i], h) - 128 * S);
                    Z[i] = 1 / (1 + Math.Exp(-az)); RH[i] = h[i] / (1 + Math.Exp(-ar));
                }
                double S2 = 0; for (int j = 0; j < H; j++) S2 += RH[j];
                for (int i = 0; i < H; i++) {
                    double an = PN[i] + ss[oU + 2 * H + i] * (dot(seg[oU + 2 * H + i], RH) - 128 * S2);
                    hn[i] = (1 - Z[i]) * Math.Tanh(an) + Z[i] * h[i];
                }
                var t = h; h = hn; hn = t;
            };
            string pr = "k: " + it.K + "\nq: " + it.Q + "\na: ";
            foreach (char ch in pr) step(vidx.ContainsKey(ch) ? vidx[ch] : vidx[' ']);
            var sbo = new StringBuilder();
            for (int s = 0; s < 400; s++) {
                double S = 0; for (int j = 0; j < H; j++) S += h[j];
                int best = 0; double mx = double.MinValue;
                for (int v = 0; v < V; v++) { double x = bias[3 * H + v] + ss[oWo + v] * (dot(seg[oWo + v], h) - 128 * S); if (x > mx) { mx = x; best = v; } }
                if (vocab[best] == 10) break;
                sbo.Append((char)vocab[best]); step(best);
            }
            string luaOut = sbo.ToString(), csOut = Generate(m, it.K, it.Q, 0, rnd, 400);
            cnt++; if (luaOut == csOut) same++;
            else Console.WriteLine("MISMATCH " + it.K + "\n  lua: " + luaOut + "\n  c#:  " + csOut);
        }
        Console.WriteLine(string.Format("lua-style vs c#: {0}/{1} identical", same, cnt));
    }

    static bool UseQ8 = false;

    // Can the network understand questions worded in ways it never saw? Each held-out question
    // ("question => topic") is asked with no topic hint (k = ?), and then with the right topic as
    // the hint; the answer must match the topic's normal answer exactly.
    static void HeldOut(string modelBin, string heldout, string data) {
        var m = Model.Load(modelBin); Quantize8(m);
        var answer = new Dictionary<string, string>();
        foreach (var line in File.ReadAllLines(data)) { var p = line.Split('\t'); if (p.Length >= 3 && !answer.ContainsKey(p[0])) answer[p[0]] = p[2]; }
        var tests = File.ReadAllLines(heldout).Where(l => l.Contains("=>")).Select(l => l.Split(new[] { "=>" }, StringSplitOptions.None)).Select(p => new[] { p[0].Trim(), p[1].Trim() }).Where(p => answer.ContainsKey(p[1])).ToList();
        int noHint = 0, hint = 0; var outs = new string[tests.Count]; var outs2 = new string[tests.Count];
        Parallel.For(0, tests.Count, i => {
            outs[i] = Generate(m, "?", tests[i][0], 0, new Random(1), 900);
            outs2[i] = Generate(m, tests[i][1], tests[i][0], 0, new Random(1), 900);
        });
        for (int i = 0; i < tests.Count; i++) {
            string want = answer[tests[i][1]];
            if (outs[i] == want) noHint++; else Console.WriteLine("  no hint [" + tests[i][0] + "] -> " + outs[i].Substring(0, Math.Min(80, outs[i].Length)));
            if (outs2[i] == want) hint++;
        }
        Console.WriteLine(string.Format("held-out questions: {0}/{1} exact with no hint, {2}/{1} with the topic as a hint", noHint, tests.Count, hint));
    }

    static void Main(string[] a) {
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        if (a[0] == "train") Train(a[1], a[2], int.Parse(a[3]), int.Parse(a[4]), a.Length > 5 ? float.Parse(a[5], ci) : 0.003f);
        else if (a[0] == "eval") {
            var m = Model.Load(a[1]); if (a.Length > 3 && a[3] == "q") Quantize(m);
            var items = LoadData(a[2], m);
            var seen = new HashSet<string>(); int n = 0, exact = 0; double sim = 0; var rnd = new Random(3);
            var lines = new List<string>();
            foreach (var it in items) {
                if (!seen.Add(it.K + "|" + it.A)) continue;
                string g = Generate(m, it.K, it.Q, 0, rnd, 400);
                n++; if (g == it.A) exact++;
                double sscore = 1.0 - (double)Lev(g, it.A) / Math.Max(g.Length, it.A.Length);
                sim += sscore;
                if (sscore < 0.9) lines.Add(string.Format("[{0:F2}] {1} -> {2}", sscore, it.K, g));
            }
            Console.WriteLine(string.Format("answers {0}, exact {1} ({2:P0}), mean similarity {3:P1}", n, exact, (double)exact / n, sim / n));
            foreach (var l in lines.Take(12)) Console.WriteLine(l);
        }
        else if (a[0] == "gen") {
            var m = Model.Load(a[1]); Quantize(m);
            var rnd = new Random(); int count = int.Parse(a[5]);
            for (int i = 0; i < count; i++) Console.WriteLine("> " + Generate(m, a[2], a[3], double.Parse(a[4], ci), rnd, 400));
        }
        else if (a[0] == "export") Export(Model.Load(a[1]), a[2]);
        else if (a[0] == "luacheck") LuaCheck(a[1], a[2], a[3]);
        else if (a[0] == "train2") Train2(a[1], a[2], int.Parse(a[3]), int.Parse(a[4]), float.Parse(a[5], ci), a.Length > 6 ? a[6] : null);
        else if (a[0] == "bench") Bench(a[1], a[2], a.Length > 3 ? a[3] : null);
        else if (a[0] == "bench8") { UseQ8 = true; Bench(a[1], a[2], a.Length > 3 ? a[3] : null); }
        else if (a[0] == "export8") Export8(Model.Load(a[1]), a[2]);
        else if (a[0] == "luacheck8") LuaCheck8(a[1], a[2], a[3]);
        else if (a[0] == "heldout") HeldOut(a[1], a[2], a[3]);
        else if (a[0] == "probe") Probe(a[1], a[2]);
        else if (a[0] == "para") Para(a[1], a[2]);
        else if (a[0] == "ask") {
            var m = Model.Load(a[1]); Quantize(m);
            Console.WriteLine(GenerateBeam(m, a[2], a[3], int.Parse(a[4]), 420));
        }
    }

    // ---- v2 data: "k \t q1|q2|... \t answer", one random phrasing per row per epoch ----
    class Row { public string K, A; public string[] Qs; public int[][] S; public int[] From; }

    static List<Row> LoadRows(string path, Model m) {
        var rows = new List<Row>();
        foreach (var line in File.ReadAllLines(path)) {
            var p = line.Split('\t'); if (p.Length < 3) continue;
            var r = new Row { K = p[0], A = p[2], Qs = p[1].Split('|') };
            r.S = new int[r.Qs.Length][]; r.From = new int[r.Qs.Length];
            for (int i = 0; i < r.Qs.Length; i++) {
                string pre = Prompt(r.K, r.Qs[i]);
                r.S[i] = (pre + r.A + "\n").Select(ch => m.Idx(ch)).ToArray(); r.From[i] = pre.Length;
            }
            rows.Add(r);
        }
        return rows;
    }

    static void Train2(string data, string outPath, int H, int epochs, float lr0, string initPath = null) {
        string vocab = BuildVocab(data);
        var m = new Model(H, vocab);
        var rnd0 = new Random(1);
        float su = (float)(1.0 / Math.Sqrt(H));
        for (int i = 0; i < m.N; i++) {
            float u = (float)(rnd0.NextDouble() * 2 - 1);
            if (i < m.oU) m.P[i] = u * 0.3f;
            else if (i < m.oB) m.P[i] = u * su;
            else if (i < m.oWo) m.P[i] = (i >= m.oB && i < m.oB + H) ? 1f : 0f;   // z-gate bias 1: remember by default
            else if (i < m.oBo) m.P[i] = u * su;
            else m.P[i] = 0;
        }
        if (initPath != null) {
            // continue from a trained brain: copy every weight of characters both vocabularies share;
            // characters new to this data keep their small random weights and a low output bias
            var o = Model.Load(initPath);
            if (o.H != H) throw new Exception("init model has hidden size " + o.H);
            Array.Copy(o.P, o.oU, m.P, m.oU, 3 * H * H + 3 * H);
            float minBo = float.MaxValue; for (int v = 0; v < o.V; v++) minBo = Math.Min(minBo, o.P[o.oBo + v]);
            int shared = 0;
            for (int c = 0; c < m.V; c++) {
                int oc = o.Vocab.IndexOf(m.Vocab[c]);
                if (oc < 0) { m.P[m.oBo + c] = minBo; continue; }
                shared++;
                Array.Copy(o.P, o.oWx + oc * 3 * H, m.P, m.oWx + c * 3 * H, 3 * H);
                Array.Copy(o.P, o.oWo + oc * H, m.P, m.oWo + c * H, H);
                m.P[m.oBo + c] = o.P[o.oBo + oc];
            }
            Console.WriteLine("initialized from " + initPath + ": " + shared + " of " + m.V + " characters shared");
        }
        var rows = LoadRows(data, m);
        int maxT = rows.Max(r => r.S.Max(s => s.Length));
        int W = Environment.ProcessorCount, B = 16;
        Console.WriteLine(string.Format("vocab {0}, hidden {1}, params {2}, rows {3}, maxlen {4}", m.V, m.H, m.N, rows.Count, maxT));
        var works = Enumerable.Range(0, W).Select(_ => new Work(m.H, m.V, maxT)).ToArray();
        var Gs = Enumerable.Range(0, W).Select(_ => new float[m.N]).ToArray();
        var G = new float[m.N]; var M1 = new float[m.N]; var M2 = new float[m.N];
        var rnd = new Random(7);
        int step = 0, totalSteps = epochs * ((rows.Count + B - 1) / B);
        var idx = Enumerable.Range(0, rows.Count).ToArray(); var pickV = new int[rows.Count];
        var losses = new double[W]; var counts = new int[W];
        var sw = Stopwatch.StartNew(); int calm = 0;
        for (int ep = 1; ep <= epochs; ep++) {
            for (int i = idx.Length - 1; i > 0; i--) { int j = rnd.Next(i + 1); int tmp = idx[i]; idx[i] = idx[j]; idx[j] = tmp; }
            for (int i = 0; i < rows.Count; i++) pickV[i] = rnd.Next(rows[i].Qs.Length);
            double epLoss = 0; long epCnt = 0;
            for (int bs = 0; bs < idx.Length; bs += B) {
                int nb = Math.Min(B, idx.Length - bs);
                Parallel.For(0, W, wi => {
                    var g = Gs[wi]; Array.Clear(g, 0, g.Length);
                    double L = 0; int C = 0;
                    for (int k = wi; k < nb; k += W) {
                        int cnt; int ri = idx[bs + k]; var r = rows[ri]; int v = pickV[ri];
                        L += Seq(m, g, r.S[v], r.From[v], works[wi], out cnt); C += cnt;
                    }
                    losses[wi] = L; counts[wi] = C;
                });
                int tot = counts.Sum(); epLoss += losses.Sum(); epCnt += tot;
                double norm = 0;
                for (int i = 0; i < m.N; i++) {
                    float s = 0; for (int wi = 0; wi < W; wi++) s += Gs[wi][i];
                    s /= tot; G[i] = s; norm += s * s;
                }
                norm = Math.Sqrt(norm);
                float clip = norm > 1.0 ? (float)(1.0 / norm) : 1f;
                step++;
                double prog = Math.Min(1.0, (double)step / totalSteps);
                double warm = Math.Min(1.0, step / 100.0);
                float lr = (float)(lr0 * warm * Math.Max(0.02, 0.5 * (1 + Math.Cos(Math.PI * prog))));
                float b1 = 0.9f, b2 = 0.999f;
                float c1 = (float)(1 - Math.Pow(b1, step)), c2 = (float)(1 - Math.Pow(b2, step));
                for (int i = 0; i < m.N; i++) {
                    float gi = G[i] * clip;
                    M1[i] = b1 * M1[i] + (1 - b1) * gi;
                    M2[i] = b2 * M2[i] + (1 - b2) * gi * gi;
                    m.P[i] -= lr * (M1[i] / c1) / ((float)Math.Sqrt(M2[i] / c2) + 1e-8f);
                }
            }
            double el = epLoss / epCnt;
            Console.WriteLine(string.Format("epoch {0}/{1} loss {2:F4} ({3:F0}s)", ep, epochs, el, sw.Elapsed.TotalSeconds));
            if (ep % 10 == 0 || ep == epochs) m.Save(outPath);
            calm = el < 0.012 ? calm + 1 : 0;
            if (calm >= 5 && ep > epochs / 3) { Console.WriteLine("converged, stopping early"); m.Save(outPath); break; }
        }
    }

    // beam search over characters; score = total log-prob / length^0.7
    static string GenerateBeam(Model m, string k, string q, int width, int maxLen) {
        if (width <= 1) return Generate(m, k, q, 0, new Random(1), maxLen);
        int H = m.H, V = m.V;
        var h0 = new float[H]; var tmp = new float[H]; var tz = new float[H]; var tr = new float[H];
        foreach (var ch in Prompt(k, q)) { Step(m, h0, tmp, tz, tr, m.Idx(ch)); var t = h0; h0 = tmp; tmp = t; }
        var beams = new List<Tuple<float[], string, double>> { Tuple.Create(h0, "", 0.0) };
        string bestDone = null; double bestDoneScore = double.MinValue; int doneCount = 0;
        var logits = new double[V];
        for (int n = 0; n < maxLen && beams.Count > 0; n++) {
            var cands = new List<Tuple<int, int, double>>();
            for (int bi = 0; bi < beams.Count; bi++) {
                var h = beams[bi].Item1; double mx = double.MinValue;
                for (int v = 0; v < V; v++) {
                    double a = m.P[m.oBo + v]; int ro = m.oWo + v * H;
                    for (int j = 0; j < H; j++) a += m.P[ro + j] * h[j];
                    logits[v] = a; if (a > mx) mx = a;
                }
                double sum = 0; for (int v = 0; v < V; v++) sum += Math.Exp(logits[v] - mx);
                double lse = mx + Math.Log(sum);
                var top = Enumerable.Range(0, V).OrderByDescending(v => logits[v]).Take(width);
                foreach (var v in top) cands.Add(Tuple.Create(bi, v, beams[bi].Item3 + logits[v] - lse));
            }
            var chosen = cands.OrderByDescending(c => c.Item3).Take(width).ToList();
            var next = new List<Tuple<float[], string, double>>();
            foreach (var c in chosen) {
                var parent = beams[c.Item1];
                if (m.Vocab[c.Item2] == '\n') {
                    // finished hypothesis: compare by average log-prob per character
                    double sc = c.Item3 / (parent.Item2.Length + 1);
                    if (sc > bestDoneScore) { bestDoneScore = sc; bestDone = parent.Item2; }
                    doneCount++;
                } else {
                    var hn = new float[H];
                    Step(m, parent.Item1, hn, tz, tr, c.Item2);
                    next.Add(Tuple.Create(hn, parent.Item2 + m.Vocab[c.Item2], c.Item3));
                }
            }
            // keep going until every surviving beam has finished; an early weak finisher must not
            // cut off a stronger answer that is still being written
            beams = next;
            if (bestDone != null && beams.Count > 0 && beams[0].Item3 / (beams[0].Item2.Length + 1) < bestDoneScore - 1.0) break;
        }
        if (bestDone != null) return bestDone;
        return beams.Count > 0 ? beams[0].Item2 : "";
    }

    // greedy decode that also reports the average log-prob of the chosen characters (confidence),
    // measured over the first `window` characters and over the whole answer
    static string GreedyConf(Model m, string k, string q, int maxLen, int window, out double confWin, out double confAll) {
        int H = m.H; var h = new float[H]; var hn = new float[H]; var tz = new float[H]; var tr = new float[H];
        var lg = new double[m.V];
        foreach (var ch in Prompt(k, q)) { Step(m, h, hn, tz, tr, m.Idx(ch)); var t = h; h = hn; hn = t; }
        var sb = new StringBuilder(); double sum = 0, sumWin = 0; int n = 0;
        for (; n < maxLen; n++) {
            double mx = double.MinValue; int best = 0;
            for (int v = 0; v < m.V; v++) {
                double a = m.P[m.oBo + v]; int ro = m.oWo + v * H;
                for (int j = 0; j < H; j++) a += m.P[ro + j] * h[j];
                lg[v] = a; if (a > mx) { mx = a; best = v; }
            }
            double s = 0; for (int v = 0; v < m.V; v++) s += Math.Exp(lg[v] - mx);
            double lp = -Math.Log(s);   // log-prob of the argmax character
            sum += lp; if (n < window) sumWin += lp;
            if (m.Vocab[best] == '\n') { n++; break; }
            sb.Append(m.Vocab[best]);
            Step(m, h, hn, tz, tr, best); var t2 = h; h = hn; hn = t2;
        }
        confAll = sum / Math.Max(1, n); confWin = sumWin / Math.Max(1, Math.Min(n, window));
        return sb.ToString();
    }

    // robustness to phrasings never seen in training: wrap a known phrasing in new words
    static void Para(string modelBin, string data) {
        var m = Model.Load(modelBin); Quantize(m);
        var rows = LoadRows(data, m).Where(r => r.K != "joke" && r.K != "fact" && r.K != "none" && !r.K.EndsWith(" +")).ToList();
        string[] tpl = { "can you explain {0} to me", "hey nova, {0}?", "i need help with {0} for my homework", "{0} please", "quick question: {0}" };
        foreach (var mode in new[] { "raw user question", "topic key as question", "raw + self-check retry" }) {
            int ok = 0, n = 0;
            var res = new bool[rows.Count * tpl.Length];
            Parallel.For(0, rows.Count * tpl.Length, idx => {
                var r = rows[idx / tpl.Length]; string q = string.Format(tpl[idx % tpl.Length], r.Qs[(idx / tpl.Length) % r.Qs.Length]);
                if (q.Length > 60) q = q.Substring(0, 60);
                double cw, ca; string g;
                if (mode == "topic key as question") g = GreedyConf(m, r.K, r.K, 420, 24, out cw, out ca);
                else {
                    g = GreedyConf(m, r.K, q, 420, 24, out cw, out ca);
                    if (mode.Contains("self-check")) for (int v = 0; v < r.Qs.Length && v < 3 && cw < -0.15; v++) g = GreedyConf(m, r.K, r.Qs[v], 900, 24, out cw, out ca);
                }
                res[idx] = g == r.A;
            });
            n = res.Length; ok = res.Count(x => x);
            Console.WriteLine(string.Format("{0,-24}: {1}/{2} exact ({3:F1}%)", mode, ok, n, 100.0 * ok / n));
        }
    }

    static void Probe(string modelBin, string data) {
        var m = Model.Load(modelBin); Quantize(m);
        var rows = LoadRows(data, m).Where(r => r.K != "joke" && r.K != "fact" && r.K != "none").ToList();
        var good = new List<double>(); var bad = new List<double>(); var goodW = new List<double>(); var badW = new List<double>();
        int fixedByVariant = 0, missed = 0;
        foreach (var r in rows) {
            double cw, ca; string g = GreedyConf(m, r.K, r.Qs[0], 420, 24, out cw, out ca);
            if (g == r.A) { good.Add(ca); goodW.Add(cw); continue; }
            bad.Add(ca); badW.Add(cw); missed++;
            Console.WriteLine(string.Format("miss [{0}] conf24 {1:F2} confAll {2:F2}", r.K, cw, ca));
            for (int v = 1; v < r.Qs.Length; v++) {
                double cw2, ca2; string g2 = GreedyConf(m, r.K, r.Qs[v], 420, 24, out cw2, out ca2);
                if (g2 == r.A) { Console.WriteLine(string.Format("   fixed by variant '{0}' (conf24 {1:F2})", r.Qs[v], cw2)); fixedByVariant++; break; }
            }
        }
        Func<List<double>, string> st = l => l.Count == 0 ? "-" : string.Format("min {0:F2} p05 {1:F2} mean {2:F2}", l.Min(), l.OrderBy(x => x).ElementAt(l.Count / 20), l.Average());
        Console.WriteLine("correct answers conf24: " + st(goodW) + " | confAll: " + st(good));
        Console.WriteLine("wrong answers   conf24: " + (badW.Count > 0 ? string.Format("max {0:F2} mean {1:F2}", badW.Max(), badW.Average()) : "-") + " | confAll max " + (bad.Count > 0 ? bad.Max().ToString("F2") : "-"));
        Console.WriteLine(string.Format("missed {0}, fixed by retrying another phrasing: {1}", missed, fixedByVariant));
    }

    // accuracy report for the model card: greedy (effort 1) vs beam 2 and 4 (effort 2, 3)
    static void Bench(string modelBin, string data, string outJson) {
        var m = Model.Load(modelBin); if (UseQ8) Quantize8(m); else Quantize(m);
        var rows = LoadRows(data, m);
        var results = new List<string>();
        foreach (int width in new[] { 1, 2, 4 }) {
            int n = 0, exact = 0; double sim = 0;
            var outs = new string[rows.Count];
            Parallel.For(0, rows.Count, i => { outs[i] = GenerateBeam(m, rows[i].K, rows[i].Qs[0], width, 900); });
            // keys like "joke" have several valid answers: score against the closest one
            var byKey = rows.GroupBy(r => r.K + "\t" + r.Qs[0]).ToDictionary(g => g.Key, g => g.Select(r => r.A).ToList());
            var seenKey = new HashSet<string>();
            for (int i = 0; i < rows.Count; i++) {
                var answers = byKey[rows[i].K + "\t" + rows[i].Qs[0]];
                if (answers.Count > 1 && !seenKey.Add(rows[i].K + "\t" + rows[i].Qs[0])) continue;   // count multi-answer keys once
                n++; if (answers.Contains(outs[i])) exact++;
                sim += answers.Max(a => 1.0 - (double)Lev(outs[i], a) / Math.Max(1, Math.Max(outs[i].Length, a.Length)));
            }
            string line = string.Format("beam {0}: exact {1}/{2} ({3:F1}%), similarity {4:F1}%", width, exact, n, 100.0 * exact / n, 100 * sim / n);
            Console.WriteLine(line);
            results.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture, "\"b{0}\":[{1:F1},{2:F1}]", width, 100.0 * exact / n, 100 * sim / n));
            if (width == 1) for (int i = 0, shown = 0; i < rows.Count && shown < 4; i++) if (!byKey[rows[i].K + "\t" + rows[i].Qs[0]].Contains(outs[i])) { Console.WriteLine("  miss [" + rows[i].K + "] " + outs[i]); shown++; }
        }
        {
            // self-check (what the calculator does at effort 1): if confidence over the first 24
            // characters is below -0.15, retry with the topic's other phrasings (up to 3 retries)
            var byKey = rows.GroupBy(r => r.K + "\t" + r.Qs[0]).ToDictionary(g => g.Key, g => g.Select(r => r.A).ToList());
            var outs = new string[rows.Count];
            Parallel.For(0, rows.Count, i => {
                var r = rows[i]; bool multi = byKey[r.K + "\t" + r.Qs[0]].Count > 1;
                for (int v = 0; v < r.Qs.Length && v < 4; v++) {
                    double cw, ca; outs[i] = GreedyConf(m, r.K, r.Qs[v], 900, 24, out cw, out ca);
                    if (multi || cw >= -0.15) break;
                }
            });
            int n = 0, exact = 0; double sim = 0; var seenKey = new HashSet<string>();
            for (int i = 0; i < rows.Count; i++) {
                var answers = byKey[rows[i].K + "\t" + rows[i].Qs[0]];
                if (answers.Count > 1 && !seenKey.Add(rows[i].K + "\t" + rows[i].Qs[0])) continue;
                n++; if (answers.Contains(outs[i])) exact++;
                sim += answers.Max(a => 1.0 - (double)Lev(outs[i], a) / Math.Max(1, Math.Max(outs[i].Length, a.Length)));
            }
            Console.WriteLine(string.Format("self-check: exact {0}/{1} ({2:F1}%), similarity {3:F1}%", exact, n, 100.0 * exact / n, 100 * sim / n));
            results.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture, "\"bc\":[{0:F1},{1:F1}]", 100.0 * exact / n, 100 * sim / n));
        }
        if (outJson != null) File.WriteAllText(outJson, "{" + string.Join(",", results) + "}");
    }

    // Decodes net.lua exactly like the Lua loader (row tables, same order) and runs the same
    // step/sample math as the Lua code, then compares with the C# model on greedy decoding.
    static void LuaCheck(string netLua, string modelBin, string data) {
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        string src = File.ReadAllText(netLua);
        int H = int.Parse(System.Text.RegularExpressions.Regex.Match(src, @"NET_H = (\d+)").Groups[1].Value);
        var vocab = System.Text.RegularExpressions.Regex.Match(src, @"NET_VOCAB = \{([^}]*)\}").Groups[1].Value.Split(',').Select(int.Parse).ToArray();
        var scales = System.Text.RegularExpressions.Regex.Match(src, @"NET_SCALES = \{([^}]*)\}").Groups[1].Value.Split(',').Select(x => double.Parse(x, ci)).ToArray();
        string W = System.Text.RegularExpressions.Regex.Match(src, @"NET_W = \[==\[(.*)\]==\]", System.Text.RegularExpressions.RegexOptions.Singleline).Groups[1].Value;
        W = new string(W.Where(ch => !char.IsWhiteSpace(ch)).ToArray());
        int V = vocab.Length; int pos = 0;
        Func<double, double> nextw = s => { int q = B64.IndexOf(W[pos]) * 64 + B64.IndexOf(W[pos + 1]); pos += 2; return (q - 2048) * s; };
        var Pw = new double[V][]; for (int c = 0; c < V; c++) { Pw[c] = new double[3 * H]; for (int k = 0; k < 3 * H; k++) Pw[c][k] = nextw(scales[0]); }
        var Ug = new double[3][][];
        for (int g = 0; g < 3; g++) { Ug[g] = new double[H][]; for (int i = 0; i < H; i++) { Ug[g][i] = new double[H]; for (int j = 0; j < H; j++) Ug[g][i][j] = nextw(scales[1]); } }
        var bg = new double[3][]; for (int g = 0; g < 3; g++) { bg[g] = new double[H]; for (int i = 0; i < H; i++) bg[g][i] = nextw(scales[2]); }
        var Wo = new double[V][]; for (int v = 0; v < V; v++) { Wo[v] = new double[H]; for (int j = 0; j < H; j++) Wo[v][j] = nextw(scales[3]); }
        var bo = new double[V]; for (int v = 0; v < V; v++) bo[v] = nextw(scales[4]);
        Console.WriteLine("decoded " + (pos / 2) + " weights, string had " + (W.Length / 2));
        var vidx = new Dictionary<int, int>(); for (int i = 0; i < V; i++) vidx[vocab[i]] = i;

        var m = Model.Load(modelBin); Quantize(m);
        var items = LoadRows(data, m).Select(r => new Item { K = r.K, Q = r.Qs[0], A = r.A }).ToList();
        var seen = new HashSet<string>(); int n = 0, same = 0; var rnd = new Random(1);
        foreach (var it in items) {
            if (!seen.Add(it.K)) continue;
            if (n >= 25) break;
            // Lua-style run
            var h = new double[H]; var hn = new double[H]; var Z = new double[H]; var RH = new double[H];
            Action<int> step = c => {
                var p = Pw[c];
                for (int i = 0; i < H; i++) {
                    double az = p[i] + bg[0][i], ar = p[H + i] + bg[1][i];
                    for (int j = 0; j < H; j++) { az += Ug[0][i][j] * h[j]; ar += Ug[1][i][j] * h[j]; }
                    Z[i] = 1 / (1 + Math.Exp(-az)); RH[i] = h[i] / (1 + Math.Exp(-ar));
                }
                for (int i = 0; i < H; i++) {
                    double an = p[2 * H + i] + bg[2][i];
                    for (int j = 0; j < H; j++) an += Ug[2][i][j] * RH[j];
                    hn[i] = (1 - Z[i]) * Math.Tanh(an) + Z[i] * h[i];
                }
                var t = h; h = hn; hn = t;
            };
            string pr = "k: " + it.K + "\nq: " + it.Q + "\na: ";
            foreach (char ch in pr) step(vidx.ContainsKey(ch) ? vidx[ch] : vidx[' ']);
            var sb = new StringBuilder();
            for (int s = 0; s < 400; s++) {
                int best = 0; double mx = double.MinValue;
                for (int v = 0; v < V; v++) { double x = bo[v]; for (int j = 0; j < H; j++) x += Wo[v][j] * h[j]; if (x > mx) { mx = x; best = v; } }
                if (vocab[best] == 10) break;
                sb.Append((char)vocab[best]); step(best);
            }
            string luaOut = sb.ToString(), csOut = Generate(m, it.K, it.Q, 0, rnd, 400);
            n++; if (luaOut == csOut) same++;
            else Console.WriteLine("MISMATCH " + it.K + "\n  lua: " + luaOut + "\n  c#:  " + csOut);
        }
        Console.WriteLine(string.Format("lua-style vs c#: {0}/{1} identical", same, n));
    }
}
