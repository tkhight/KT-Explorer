using System.Windows.Controls;
using System.Windows.Input;

namespace KT_Explorer.Views;

/// <summary>名前の入力欄(一覧・ツリー)の、マウスでの選択をエクスプローラーと同じ動きにする。</summary>
internal static class NameBoxSelection
{
    /// <summary>
    /// WPF の TextBox は、選択されている文字の上からのドラッグを「文字の移動」にするので、入力欄を出した直後(全体が選択されている)は
    /// 範囲を選び直せない。押した時点で選択を解除して、そこから選び始められるようにする。
    /// </summary>
    public static void RestartOnPress(object sender, MouseButtonEventArgs e)
    {
        // ダブルクリック(単語の選択)と Shift+クリック(範囲を伸ばす)は、そのまま
        if (sender is not TextBox { SelectionLength: > 0 } box || e.ClickCount != 1 || (Keyboard.Modifiers & ModifierKeys.Shift) != 0) return;
        int index = box.GetCharacterIndexFromPoint(e.GetPosition(box), true);
        if (index >= 0) box.Select(index, 0);
    }
}
