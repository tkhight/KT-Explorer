using CommunityToolkit.Mvvm.ComponentModel;
using KT_Explorer.Services;

namespace KT_Explorer.ViewModels;

/// <summary>
/// ペインにするタブを、タブバーをクリックして選ぶ(選択モード)。クリックした順に番号が付き、番号の順がペインの左からの順になる。
/// グループを切り替えても選択は残る。
/// </summary>
public partial class MainViewModel
{
    /// <summary>選んだもの。Tab が null のものは、一覧・ツリーで右クリックした、タブの無いフォルダ。</summary>
    private sealed record PanePick(FolderTabViewModel? Tab, TabGroupViewModel? Group, string Path);

    private readonly List<PanePick> _panePicks = new();

    [ObservableProperty] private bool _isPickingPanes;
    [ObservableProperty] private string _panePickText = "";
    [ObservableProperty] private bool _canCreatePickedPanes;

    /// <summary>選択モードに入る。右クリックから入るときは、そのフォルダ(タブならそのタブ)を 1 番目にする。</summary>
    public void StartPanePick(string? firstPath = null, FolderTabViewModel? firstTab = null)
    {
        CancelPanePick();
        IsPickingPanes = true;
        var group = firstTab == null ? null : Groups.FirstOrDefault(g => g.Tabs.Contains(firstTab));
        if (group != null) _panePicks.Add(new PanePick(firstTab, group, firstTab!.Path));
        else if (firstPath != null) _panePicks.Add(new PanePick(null, _selectedGroup, firstPath));
        RefreshPanePick();
    }

    /// <summary>
    /// 選択モードでタブをクリックしたとき。そのタブの中身を表示して、まだ選んでいなければ選ぶ。
    /// 外すのは、表示中のタブをもう一度クリックしたときだけ(中身を見直すだけで、番号が外れないように)。
    /// </summary>
    public void ClickPickTab(TabBase tab)
    {
        if (!IsPickingPanes || tab is not FolderTabViewModel folder) return;
        bool shown = ReferenceEquals(folder, _selectedTab);
        if (shown || !_panePicks.Any(p => p.Tab == folder)) TogglePanePick(folder);
        SelectedTab = folder;
    }

    /// <summary>タブの選択を切り替える。ペインタブと、4 つ目は選べない。</summary>
    public void TogglePanePick(TabBase tab)
    {
        if (!IsPickingPanes || tab is not FolderTabViewModel folder) return;
        if (_panePicks.RemoveAll(p => p.Tab == folder) > 0) folder.PickNumber = 0; // 外した
        else if (_panePicks.Count < PaneRequest.Max) _panePicks.Add(new PanePick(folder, null, folder.Path));
        RefreshPanePick();
    }

    /// <summary>選んだ順にペインを作り、選択モードを終える。数が足りない・フォルダが無いときは、何もせず false。</summary>
    public bool CreatePickedPanes()
    {
        RefreshPanePick();
        if (!CanCreatePickedPanes) return false;
        // タブは、今いるフォルダと、今あるグループを使う
        var paths = _panePicks.Select(p => p.Tab?.Path ?? p.Path).ToList();
        var sources = _panePicks.Select(p => p.Tab == null ? p.Group : Groups.FirstOrDefault(g => g.Tabs.Contains(p.Tab))).ToList();
        if (!CreatePanes(paths, sources)) return false;
        CancelPanePick();
        return true;
    }

    public void CancelPanePick()
    {
        foreach (var p in _panePicks)
            if (p.Tab != null) p.Tab.PickNumber = 0;
        _panePicks.Clear();
        IsPickingPanes = false;
        PanePickText = "";
        CanCreatePickedPanes = false;
    }

    /// <summary>無くなったタブ(グループの削除など)を外し、番号と案内の文を更新する。</summary>
    private void RefreshPanePick()
    {
        if (!IsPickingPanes) return;
        _panePicks.RemoveAll(p => p.Tab != null && !Groups.Any(g => g.Tabs.Contains(p.Tab)));
        for (int i = 0; i < _panePicks.Count; i++)
            if (_panePicks[i].Tab is { } tab) tab.PickNumber = i + 1;

        var names = _panePicks.Select((p, i) => $"{i + 1}: {p.Tab?.Title ?? FolderName(p.Path)}");
        PanePickText = $"ペインにするタブをクリックしてください   選択 {_panePicks.Count} / {PaneRequest.Max}"
            + (_panePicks.Count > 0 ? $"({string.Join("、", names)})" : "");
        CanCreatePickedPanes = PaneRequest.IsValidCount(_panePicks.Count);
    }
}
