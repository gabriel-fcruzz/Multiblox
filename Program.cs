using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace MultiRoblox
{
    static class Program
    {
        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            using (new Mutex(true, "MultiRoblox_App", out bool primeira))
            {
                if (!primeira) { MessageBox.Show("O Multi Roblox já está aberto."); return; }
                Application.Run(new Janela());
            }
        }
    }

    // Ocupa os nomes que o Roblox usa para detectar outra instancia aberta.
    // Nao toca no processo nem nos arquivos do Roblox.
    sealed class Trava : IDisposable
    {
        static readonly string[] Nomes = { "ROBLOX_singletonEvent", "ROBLOX_singletonMutex" };
        readonly List<Mutex> _mutexes = new List<Mutex>();
        public bool Ativa => _mutexes.Count == Nomes.Length;

        public bool Tentar()
        {
            if (Ativa) return true;
            if (!Roblox.FecharBandeja()) return false; // a trava precisa vir antes do Roblox
            try
            {
                foreach (var nome in Nomes)
                {
                    var m = new Mutex(true, nome, out bool criado);
                    _mutexes.Add(m);
                    if (!criado) { Dispose(); return false; }
                }
            }
            // O nome ja existe (com outro tipo de objeto ou sem acesso)
            catch (Exception e) when (e is WaitHandleCannotBeOpenedException || e is UnauthorizedAccessException || e is IOException)
            {
                Dispose();
            }
            return Ativa;
        }

        public void Dispose()
        {
            foreach (var m in _mutexes) m.Dispose();
            _mutexes.Clear();
        }
    }

    // Segura o arquivo de cookies que todos os clientes compartilham, para um nao
    // sobrescrever o login do outro (causa do erro 773 em teleportes).
    // So abre com acesso exclusivo: o conteudo nunca e lido nem alterado.
    sealed class TravaCookies : IDisposable
    {
        static readonly string Arquivo = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Roblox", "LocalStorage", "RobloxCookies.dat");
        FileStream _arquivo;

        public bool Tentar()
        {
            if (_arquivo != null) return true;
            try { _arquivo = new FileStream(Arquivo, FileMode.Open, FileAccess.Read, FileShare.None); }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { } // nao existe ou esta em uso
            return _arquivo != null;
        }

        public void Dispose() { _arquivo?.Dispose(); _arquivo = null; }
    }

    static class Roblox
    {
        const string Processo = "RobloxPlayerBeta";

        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr depois, int x, int y, int cx, int cy, uint flags);

        static T Com<T>(Func<Process[], T> f)
        {
            var ps = Process.GetProcessesByName(Processo);
            try { return f(ps); } finally { foreach (var p in ps) p.Dispose(); }
        }

        public static bool Aberto() => Com(ps => ps.Length > 0);

        public static int Janelas() => Com(ps => ps.Count(p => p.MainWindowHandle != IntPtr.Zero));

        // Ao fechar a janela, o Roblox se reabre escondido na bandeja e segura a trava.
        // Encerra esse resto; devolve false se houver jogo aberto ou cliente ainda iniciando.
        public static bool FecharBandeja() => Com(ps =>
        {
            try
            {
                if (ps.Any(p => p.MainWindowHandle != IntPtr.Zero || DateTime.Now - p.StartTime < TimeSpan.FromSeconds(15))) return false;
                foreach (var p in ps) p.Kill();
                return ps.All(p => p.WaitForExit(2000));
            }
            catch (Exception e) when (e is InvalidOperationException || e is System.ComponentModel.Win32Exception) { return false; } // tenta no proximo ciclo
        });

        public static void FecharTudo() => Com(ps =>
        {
            foreach (var p in ps)
                try { p.Kill(); } catch (Exception e) when (e is InvalidOperationException || e is System.ComponentModel.Win32Exception) { }
            return 0;
        });

        public static void LadoALado(Rectangle area) => Com(ps =>
        {
            var js = ps.Select(p => p.MainWindowHandle).Where(h => h != IntPtr.Zero).ToArray();
            if (js.Length == 0) return 0;
            int cols = (int)Math.Ceiling(Math.Sqrt(js.Length));
            int lins = (int)Math.Ceiling(js.Length / (double)cols);
            int w = area.Width / cols, h2 = area.Height / lins;
            for (int i = 0; i < js.Length; i++)
            {
                ShowWindow(js[i], 9); // SW_RESTORE
                SetWindowPos(js[i], IntPtr.Zero, area.X + i % cols * w, area.Y + i / cols * h2, w, h2, 0x0040); // SWP_SHOWWINDOW
            }
            return 0;
        });
    }

    sealed class Conta
    {
        public string Pasta;
        public string Nome;
        public WebView2 Web;
        public string Url = "https://www.roblox.com/home"; // pagina a abrir quando o navegador iniciar
        public override string ToString() => Nome;
    }

    sealed class Janela : Form
    {
        static readonly string Raiz = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MultiRoblox", "contas");
        static readonly Color Fundo = Color.FromArgb(25, 27, 31), Lateral = Color.FromArgb(35, 38, 44), Botao = Color.FromArgb(56, 61, 71);

        readonly Trava _trava = new Trava();
        readonly TravaCookies _cookies = new TravaCookies();
        readonly System.Windows.Forms.Timer _timer = new System.Windows.Forms.Timer { Interval = 1500 };
        readonly Label _status = new Label { Dock = DockStyle.Top, Height = 84, Padding = new Padding(4), TextAlign = ContentAlignment.MiddleLeft };
        readonly ListBox _lista = new ListBox
        {
            Dock = DockStyle.Fill, BorderStyle = BorderStyle.None, BackColor = Lateral, ForeColor = Color.White,
            Font = new Font("Segoe UI", 12f), IntegralHeight = false
        };
        readonly Panel _area = new Panel { Dock = DockStyle.Fill };
        readonly Label _dica = new Label
        {
            Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleCenter, Font = new Font("Segoe UI", 13f),
            Text = "Adicione uma conta, faça login no Roblox\ne clique em Jogar em qualquer jogo.\n\nRepita com outra conta para abrir outra instância."
        };

        public Janela()
        {
            AutoScaleDimensions = new SizeF(96f, 96f);
            AutoScaleMode = AutoScaleMode.Dpi;
            Text = "Multi Roblox";
            Font = new Font("Segoe UI", 9.5f);
            ClientSize = new Size(1200, 760);
            MinimumSize = new Size(800, 500);
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Fundo;
            ForeColor = Color.White;

            var lateral = new Panel { Dock = DockStyle.Left, Width = 230, BackColor = Lateral, Padding = new Padding(10) };
            lateral.Controls.Add(_lista); // o Fill entra primeiro
            lateral.Controls.Add(_status);
            lateral.Controls.Add(NovoBotao("+ Adicionar conta", Adicionar));
            lateral.Controls.Add(NovoBotao("Remover conta", Remover));
            lateral.Controls.Add(NovoBotao("Abrir este jogo em todas", MesmoJogo));
            lateral.Controls.Add(NovoBotao("Janelas lado a lado", () => Roblox.LadoALado(Screen.FromControl(this).WorkingArea)));
            lateral.Controls.Add(NovoBotao("Fechar todos os Roblox", FecharRoblox));
            _area.Controls.Add(_dica);
            Controls.Add(_area);
            Controls.Add(lateral);

            _lista.SelectedIndexChanged += async (s, e) => await Mostrar(_lista.SelectedItem as Conta);
            _timer.Tick += (s, e) => AtualizarStatus();
            Load += (s, e) => { Carregar(); AtualizarStatus(); _timer.Start(); };
            FormClosing += (s, e) =>
            {
                if (e.CloseReason == CloseReason.UserClosing && Roblox.Janelas() > 0 && !Confirmar(
                    "Fechar o app desativa o modo multi-instância. Os jogos abertos podem ser afetados. Fechar mesmo assim?"))
                    e.Cancel = true;
            };
            FormClosed += (s, e) => { _timer.Stop(); _trava.Dispose(); _cookies.Dispose(); };
        }

        static Button NovoBotao(string texto, Action acao)
        {
            var b = new Button { Text = texto, Dock = DockStyle.Bottom, Height = 38, FlatStyle = FlatStyle.Flat, BackColor = Botao, ForeColor = Color.White };
            b.FlatAppearance.BorderColor = Lateral;
            b.Click += (s, e) => acao();
            return b;
        }

        bool Confirmar(string texto) =>
            MessageBox.Show(this, texto, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Warning) == DialogResult.Yes;

        void AtualizarStatus()
        {
            bool ok = _trava.Tentar();
            bool cookies = ok && _cookies.Tentar();
            _status.ForeColor = ok ? Color.LightGreen : Color.Orange;
            _status.Text = ok
                ? "● Multi-instância ativa\nJanelas abertas: " + Roblox.Janelas() + "\nProteção de teleporte: " + (cookies ? "sim" : "não")
                : "● Inativa: feche os jogos\ne aguarde alguns segundos";
        }

        void Carregar()
        {
            Directory.CreateDirectory(Raiz);
            foreach (var d in new DirectoryInfo(Raiz).GetDirectories().OrderBy(d => d.CreationTimeUtc))
            {
                var arq = Path.Combine(d.FullName, "nome.txt");
                if (File.Exists(arq)) _lista.Items.Add(new Conta { Pasta = d.FullName, Nome = File.ReadAllText(arq) });
                else ApagarPasta(d.FullName); // resto de uma conta removida
            }
        }

        void Adicionar()
        {
            var nome = PedirNome();
            if (nome == null) return;
            var c = new Conta { Nome = nome, Pasta = Path.Combine(Raiz, Guid.NewGuid().ToString("N")) };
            Directory.CreateDirectory(c.Pasta);
            File.WriteAllText(Path.Combine(c.Pasta, "nome.txt"), nome);
            _lista.Items.Add(c);
            _lista.SelectedItem = c;
        }

        async void Remover()
        {
            if (!(_lista.SelectedItem is Conta c)) return;
            if (!Confirmar("Remover \"" + c.Nome + "\" deste app? O login salvo aqui será apagado. A conta no Roblox não é afetada.")) return;
            _lista.Items.Remove(c);
            c.Web?.Dispose();
            c.Web = null;
            _dica.Visible = true;
            File.Delete(Path.Combine(c.Pasta, "nome.txt"));
            // O navegador demora um pouco para soltar os arquivos; o que sobrar sai na proxima abertura.
            for (int i = 0; i < 10 && !ApagarPasta(c.Pasta); i++) await Task.Delay(500);
        }

        static bool ApagarPasta(string pasta)
        {
            try { if (Directory.Exists(pasta)) Directory.Delete(pasta, true); return true; }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { return false; }
        }

        // Leva todas as contas para a pagina atual; o clique em Jogar continua sendo seu.
        void MesmoJogo()
        {
            var url = (_lista.SelectedItem as Conta)?.Web?.CoreWebView2?.Source;
            if (url == null || !Uri.TryCreate(url, UriKind.Absolute, out var u) || u.Scheme != "https"
                || u.Host != "www.roblox.com" || !u.AbsolutePath.Contains("/games/"))
            {
                MessageBox.Show(this, "Abra primeiro a página de um jogo na conta selecionada.", Text);
                return;
            }
            foreach (var c in _lista.Items.Cast<Conta>().Where(c => c != _lista.SelectedItem))
            {
                c.Url = url; // contas ainda nao abertas carregam ao serem selecionadas
                c.Web?.CoreWebView2?.Navigate(url);
            }
        }

        void FecharRoblox()
        {
            if (!Roblox.Aberto()) return;
            if (Confirmar("Fechar TODAS as janelas do Roblox agora?")) Roblox.FecharTudo();
        }

        async Task Mostrar(Conta c)
        {
            foreach (var outra in _lista.Items.Cast<Conta>())
                if (outra.Web != null) outra.Web.Visible = outra == c;
            _dica.Visible = c == null;
            if (c == null || c.Web != null) return;

            var web = c.Web = new WebView2 { Dock = DockStyle.Fill };
            _area.Controls.Add(web);
            try
            {
                // Uma pasta de dados por conta = cookies e login separados
                var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(c.Pasta, "navegador"));
                await web.EnsureCoreWebView2Async(env);
                web.CoreWebView2.Navigate(c.Url);
            }
            catch (Exception e)
            {
                if (c.Web != web || IsDisposed) return; // conta removida ou app fechado durante a abertura
                c.Web = null;
                web.Dispose();
                _dica.Visible = true;
                _lista.ClearSelected();
                MessageBox.Show(this, e is WebView2RuntimeNotFoundException
                    ? "Falta o Microsoft Edge WebView2 Runtime. Instale pelo site da Microsoft e tente de novo."
                    : "Não consegui abrir o navegador desta conta:\n" + e.Message, Text);
            }
        }

        string PedirNome()
        {
            using (var f = new Form
            {
                AutoScaleDimensions = new SizeF(96f, 96f), AutoScaleMode = AutoScaleMode.Dpi,
                Text = "Nova conta", ClientSize = new Size(320, 110), FormBorderStyle = FormBorderStyle.FixedDialog,
                StartPosition = FormStartPosition.CenterParent, MaximizeBox = false, MinimizeBox = false, Font = Font
            })
            {
                var rotulo = new Label { Text = "Apelido para identificar a conta:", Location = new Point(12, 12), AutoSize = true };
                var caixa = new TextBox { Location = new Point(12, 36), Width = 296, MaxLength = 40 };
                var ok = new Button { Text = "Adicionar", Location = new Point(208, 70), Size = new Size(100, 30), DialogResult = DialogResult.OK };
                f.Controls.AddRange(new Control[] { rotulo, caixa, ok });
                f.AcceptButton = ok;
                return f.ShowDialog(this) == DialogResult.OK && caixa.Text.Trim() != "" ? caixa.Text.Trim() : null;
            }
        }
    }
}
