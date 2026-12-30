"""Load the real HTTP and snapshot pages in temporary Chrome profiles."""
import os
import json
import shutil
from unittest.mock import patch
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

REVIEW = Path(__file__).resolve().parents[2] / "剧情重构/review_tool"
sys.path.insert(0, str(REVIEW))
from launch_review import snapshots
from server import ReviewHandler, ReusableTCPServer
import server
import draft_edits


CHECK = r"""
<script>
function check(ok, label) {
  if (!ok) throw Error(label);
}
async function inspectPage() {
  if (typeof appState !== 'undefined') {
    document.querySelector('[data-tab="effect"]').click();
    check(els.navList.querySelectorAll('[data-fly-node]').length === 12, 'chapter effects');
    els.navList.querySelector('[data-fly-node="ch2_d3_imp_drop"]').click();
    check(appState.selectedNode === 'ch2_d3_imp_drop', 'graph exact row');
    check(els.drawerBody.querySelector('[data-effect="signal.interference"]').textContent.includes('不扣格'), 'drawer interference');
    check(els.backToReviewLink.href.includes('node=ch2_d3_imp_drop'), 'back link');
    check(els.nodesLayer.querySelector('.focused-node [data-effect="signal.interference"]'), 'selected graph card');
    els.searchInput.value = '震动';
    els.btnSearch.click();
    check(els.drawerBody.querySelector('[data-effect="device.pulse"]'), 'effect search');
    const q = id => document.getElementById(id);
    const tool = name => document.querySelector('[data-cue="'+name+'"]').click();
    const choose = value => {
      q('cueApi').value=value;
      q('cueApi').dispatchEvent(new Event('change'));
    };
    const select = id => focusOnBlock(appState.nodeToBlock.get(id),true,id);
    const story = appState.draftData, nodes = story.nodes;
    const original = JSON.stringify(appState.origData);
    const before = JSON.stringify(story);
    window.confirm = () => true;
    tool('after');
    choose('visual.animation');
    check(q('outcome').options[1].disabled && q('cueApply').disabled,'mock gate');
    q('skippable').click();
    check(!q('outcome').options[1].disabled,'skip enabled');
    choose('device.area');
    q('outcome').value='denied';
    q('outcome').dispatchEvent(new Event('input',{bubbles:true}));
    check(q('cueResult').textContent.includes('→ no') && JSON.stringify(story)===before,'mock branch');
    choose('signal.decrement');
    check(q('cueResult').textContent.includes('锁定'),'last bar');
    q('replay').click();
    check(q('cueResult').textContent.includes('保持'),'replay');
    q('cueCancel').click();
    const choice = nodes.ch2_d2_plaza_main_choice;
    const saved = structuredClone(choice);
    choice.options[1].next=choice.options[0].next;
    select('ch2_d2_plaza_main_choice');
    tool('after');
    check(!q('cueRoute').value,'explicit edge');
    q('cueRoute').value='1';
    q('cueApply').click();
    const added = choice.options[1].next;
    check(els.backToReviewLink.href.includes('node='+nodes[added].next),'disk anchor');
    check(added!==choice.options[0].next && nodes[added].next===choice.options[0].next && appState.selectedNode===added,'single option');
    tool('edit');
    choose('chat.banner');
    q('param').value='安全 <b>预览</b>';
    q('param').dispatchEvent(new Event('input',{bubbles:true}));
    q('cueApply').click();
    check(nodes[added].actionType==='toast' && !els.drawerBody.querySelector('.cue b'),'edit');
    tool('remove');
    tool('before');
    q('cueRoute').value='all';
    q('cueApply').click();
    check(choice.options[0].next===choice.options[1].next && choice.options[0].next!==saved.options[0].next,'all incoming');
    tool('remove');
    choice.options[1].next=saved.options[1].next;
    select('ch2_d2_plaza_main_choice');
    tool('after');
    q('cueRoute').value=String(choice.options.length);
    q('cueApply').click();
    check(nodes[choice.timeoutNext].next===saved.timeoutNext && choice.timeoutSec===saved.timeoutSec,'timeout');
    tool('remove');
    const cond = nodes.ch2_d1_wall_deep, yes=cond.trueNext, no=cond.falseNext;
    select('ch2_d1_wall_deep');
    tool('after');
    q('cueRoute').value='1';
    q('cueApply').click();
    check(cond.trueNext===yes && nodes[cond.falseNext].next===no,'false branch');
    tool('remove');
    check(JSON.stringify(story)===before && JSON.stringify(appState.origData)===original,'round trip');
    els.sourceGroup.querySelector('[data-src="original"]').click();
    check(!document.querySelector('[data-cue]'),'original read only');
    els.sourceGroup.querySelector('[data-src="draft"]').click();
    cueEditor.reset();
    select('ch2_d3_imp_vib');
    tool('after');
    choose('signal.interference');
    q('cueApply').click();
    const inserted = appState.selectedNode;
    q('cueUndo').click();
    check(!appState.draftData.nodes[inserted] && q('cueDirty').hidden,'undo');
    q('cueRedo').click();
    check(appState.draftData.nodes[inserted] && !q('cueDirty').hidden,'redo');
    if (location.protocol === 'file:') {
      check(q('cueSave').disabled,'offline read only');
      return;
    }
    const read = async () => (await fetch('/api/story?chapter=chapter_02')).json();
    const old = appState.version;
    check(!q('cueSave').disabled,'save enabled');
    await q('cueSave').onclick();
    const first = await read();
    check(first.draft.nodes[inserted]?.actionType==='signal_glitch' && q('cueDirty').hidden &&
      first.draftVersion!==old && q('cueUndo').disabled,'insert saved '+q('cueStatus').textContent);
    tool('edit');
    choose('device.pulse');
    q('cueApply').click();
    appState.version=old;
    await q('cueSave').onclick();
    check(q('cueStatus').textContent.includes('已变化') && !q('cueDirty').hidden &&
      (await read()).draftVersion===first.draftVersion,'stale save refused');
    appState.version=first.draftVersion;
    await q('cueSave').onclick();
    check((await read()).draft.nodes[inserted].actionType==='vibrate','edit saved');
    tool('remove');
    await q('cueSave').onclick();
    check((await read()).draftVersion===old,'exact bytes restored');
  } else {
    els.anchorSelect.value = 'ch2_d3_imp_vib';
    check(els.anchorSelect.value, 'anchor');
    els.anchorSelect.dispatchEvent(new Event('change'));
    const cues = els.rightLog.querySelectorAll('.cue');
    check(cues[0].dataset.effect === 'device.pulse', 'pulse first');
    check(cues[1].dataset.effect === 'signal.interference', 'interference second');
    check(cues[1].textContent.includes('不扣格'), 'visual only');
    check(!els.rightLog.querySelector('.bubble')?.textContent.includes('六楼信号剧烈波动'), 'no fake message');
    check(renderTraceStepsHtml(tracePreview('ch2_d3_imp_vib')).includes('不扣格'), 'inspector');
    state.jumpId = null;
    els.chkEffects.click();
    check(!els.rightLog.querySelector('.cue'), 'hide cues');
    els.chkEffects.click();
    check(els.rightLog.querySelectorAll('.cue').length >= 2, 'show cues');
    const testNodes = {
      t_add:{type:'set_var',varName:'test',varOp:'add',varValue:1,next:'t_if'},
      t_if:{type:'condition',varName:'test',varOp:'>=',varValue:1,trueNext:'ok',falseNext:'bad'},
      ok:{type:'choice',options:[]}, bad:{type:'choice',options:[]}
    };
    Object.assign(state.orig.nodes,testNodes);
    Object.assign(state.draft.nodes,testNodes);
    check(tracePreview('t_add')[1].matched && !Object.hasOwn(state.vars,'test'),'preview isolation');
    state.leftNode = state.rightNode = 't_add';
    advanceSide('left');
    advanceSide('right');
    check(state.leftNode === 'ok' && state.rightNode === 'ok' && state.vars.test === 1,'column isolation');
    const visual = ReviewEffects.markup({type:'system_action',actionType:'signal_glitch'});
    check(visual.includes('不扣格'), 'visual only');
    const injected = ReviewEffects.markup({type:'system_action',actionType:'vibrate',text:'<b>Hi</b>'});
    check(injected.includes('&lt;b&gt;'), 'escape text');
  }
}
window.addEventListener('load', () => {
  let tries=0;
  const timer=setInterval(async ()=>{
    try {
      if (!(typeof appState !== 'undefined' ? appState.coords?.size : state.draft) && ++tries<100) return;
      clearInterval(timer);
      await inspectPage();
      document.title='CHECK-PASS';
    } catch (e) {
      clearInterval(timer);
      document.title='CHECK-FAIL '+String(e);
    }
  },50);
});
</script>
"""


class TestPage(ReviewHandler):
    def _send_file(self, path):
        if path.suffix != ".html":
            return super()._send_file(path)
        payload = path.read_bytes() + CHECK.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def verify(browser, folder, url):
    raw = subprocess.check_output([
        browser, "--headless", "--no-first-run", "--disable-extensions",
        "--disable-background-networking", "--disable-gpu", "--window-size=1500,980",
        "--user-data-dir=" + str(folder / "profile"), "--virtual-time-budget=6500",
        "--dump-dom", url + "?chapter=chapter_02",
    ], timeout=60, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    title = raw.decode("utf8").split("<title>")[-1].split("</title>")[0]
    if title != "CHECK-PASS":
        raise RuntimeError(url + " " + title[:200])
    print("PASS", url.split(":")[0], url.rsplit("/", 1)[-1])


def verify_storage(folder):
    path = folder / 'chapter_01_draft.json'
    shutil.copy2(server.DRAFTS_DIR / path.name, path)
    raw = path.read_bytes()
    story = json.loads(raw)
    key = 'cue_' + '1'*32
    anchor = story['entryNode']
    op = dict(kind='insert', id=key, target=story['nodes'][anchor]['next'],
              edges=[[anchor,'next']], effect=dict(type='system_action',actionType='vibrate'))
    request = dict(chapter='chapter_01',version=draft_edits.version(raw),ops=[op])
    for bad in [dict(op, effect={'type':'capability','capability':'device.area'}),
                dict(op, target='missing'), dict(op, kind='remove',id=anchor),
                dict(op, kind='edit',id=anchor)]:
        try:
            draft_edits.save(folder, dict(request,ops=[bad]))
        except ValueError:
            pass
        else:
            raise AssertionError('invalid edit accepted')
    for failure in ('write_synced','os.replace'):
        with patch('draft_edits.' + failure, side_effect=OSError('simulated')):
            try:
                draft_edits.save(folder,request)
            except OSError:
                pass
            else:
                raise AssertionError('failure ignored')
        assert path.read_bytes() == raw
    result = draft_edits.save(folder,request)
    assert (folder / result['backup']).read_bytes() == raw
    assert json.loads(path.read_bytes())['stats']['reachableNodes'] == story['stats']['reachableNodes']+1
    print('PASS draft safeguards')


def main():
    browser = os.getenv("BROWSER_EXE", r"C:\Program Files\Google\Chrome\Application\chrome.exe")
    with tempfile.TemporaryDirectory(prefix="story-review-") as temp:
        root = Path(temp)
        verify_storage(root)
        source = server.DRAFTS_DIR / 'chapter_02_draft.json'
        server.DRAFTS_DIR = root / 'drafts'
        server.DRAFTS_DIR.mkdir()
        shutil.copy2(source, server.DRAFTS_DIR / source.name)
        with ReusableTCPServer(("127.0.0.1", 0), TestPage) as http:
            threading.Thread(target=http.serve_forever, daemon=True).start()
            try:
                for name in ("index.html", "graph.html"):
                    verify(browser, root, f"http://127.0.0.1:{http.server_address[1]}/{name}")
            finally:
                http.shutdown()
        backups = sorted((server.DRAFTS_DIR / 'backups/review').glob('*.json'))
        assert len(backups) == 3 and backups[0].read_bytes() == source.read_bytes()
        assert (server.DRAFTS_DIR / source.name).read_bytes() == source.read_bytes()
        snapshots(root)
        for name in ("index.html", "graph.html"):
            page = root / name
            with page.open("ab") as out:
                out.write(CHECK.encode())
            verify(browser, root, page.as_uri())


if __name__ == "__main__":
    main()
