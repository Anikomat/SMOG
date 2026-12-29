"""Check model fallbacks without touching installed assets."""
from profile_sim import *
from tempfile import TemporaryDirectory

def check(tag,args,folder):
    sec,msg=engine('startup_'+tag,'position_modes',args,game=folder)
    assert 'CONFIG 0 failures' in msg,msg
    print(tag,msg.strip().splitlines()[-2])

def verify():
    for tag,flags in [('ordinary',[]),('previous',['--no-fire-sites']),('pace',['--no-fire-pace']),
                      ('both_off',['--no-fire-sites','--no-fire-pace']),('trial',['--siting-trial'])]:
        check(tag,flags,GAME)
    # This disposable directory contains only local copies of the headless scripts and JSON.
    with TemporaryDirectory(prefix='fallback-',dir=STORE) as root:
        copy=Path(root).resolve()
        assert copy.parent==STORE.resolve() and copy.is_relative_to(ROOT.resolve())
        snapshot(copy)
        model=copy/'assets/firing_positions.json'
        candidate=read(model)
        model.unlink()
        check('missing',['--expect-missing'],copy)
        candidate['features'].reverse()
        write(model,candidate)
        check('bad_header',['--expect-missing'],copy)
    print("All seven start modes passed.")

if __name__=='__main__':verify()
