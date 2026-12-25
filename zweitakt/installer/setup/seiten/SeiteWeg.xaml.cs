using System.Collections.Generic;
using System.Windows;

namespace ZweitaktSetup.Seiten
{
    public partial class SeiteWeg : Seite
    {
        public SeiteWeg() { InitializeComponent(); }
        public void Setzen(string text) { Text.Text = text; }
        void Zu_Click(object s, RoutedEventArgs e) { F.Schliessen_(); }
    }
}
