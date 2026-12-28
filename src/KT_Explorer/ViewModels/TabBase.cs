using System.Windows.Media;
using CommunityToolkit.Mvvm.ComponentModel;
using KT_Explorer.Models;

namespace KT_Explorer.ViewModels;

/// <summary>タブバーに並ぶ項目の共通基底(通常のフォルダタブ / ペインタブ)。</summary>
public abstract partial class TabBase : ObservableObject, IDisposable
{
    [ObservableProperty] private string _title = "";

    /// <summary>同じ名前のタブがあるときに、名前の後ろに添える親フォルダの名前(添えないときは "")。</summary>
    [ObservableProperty] private string _titleHint = "";

    /// <summary>ピン留め。ピン留めされたフォルダタブは、そこから別のフォルダへ移動すると、移動先を新しいタブで開く(ペインタブは対象外)。</summary>
    [ObservableProperty] private bool _isPinned;

    partial void OnIsPinnedChanged(bool value) => OnPinChanged(value);

    /// <summary>ピン留めを付けた・外した(タブの種類ごとの後始末)。</summary>
    protected virtual void OnPinChanged(bool pinned) { }

    /// <summary>タブの色(<see cref="TabColors.Palette"/> の #RRGGBB)。色なしは null。</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(TabColorBrush))]
    [NotifyPropertyChangedFor(nameof(TabTintBrush))]
    private string? _tabColor;

    /// <summary>タブの下の線の色(色なしは透明)。</summary>
    public Brush TabColorBrush => TabColors.Brush(TabColor);

    /// <summary>タブの背景の薄い色(色なしは透明)。</summary>
    public Brush TabTintBrush => TabColors.Brush(TabColor, 60);

    /// <summary>ペインにするタブを選んでいるときの番号(1〜3)。選んでいなければ 0。</summary>
    [ObservableProperty] private int _pickNumber;

    /// <summary>ペインタブか(タブの左に、ペインの図柄を出す)。</summary>
    public virtual bool IsPane => false;

    /// <summary>タブの左に出すアイコン(フォルダタブはフォルダのアイコン。ペインタブは、タイトルの ▥ で表すので無し)。</summary>
    public virtual ImageSource? Icon => null;

    /// <summary>アイコンに重ねるオーバーレイ(OneDrive・SVN などの状態)。</summary>
    public virtual ImageSource? OverlayIcon => null;

    /// <summary>タブを閉じるとき、ファイル監視などの資源を解放する。</summary>
    public virtual void Dispose() { }

    /// <summary>タブにホバーしたときに出す説明(完全なパスなど)。</summary>
    public virtual string ToolTipText => Title;
}
