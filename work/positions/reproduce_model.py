"""Recreate the deployed parameters using only the saved training and development split."""
from lab import HERE,ROOT, GAME, Path, read, write
from tempfile import TemporaryDirectory
import hashlib
import fit
from calibrate import POLICIES

def verify():
    baseline=read(HERE/'selection.json')
    assert baseline['variant']=='selective'
    with TemporaryDirectory(dir=HERE,prefix='repeat-') as tmp:
        dest=Path(tmp).resolve()
        assert dest.parent==HERE.resolve() and dest.is_relative_to(ROOT.resolve())
        # fit.Data resolves the original, immutable samples via lab.dataset.
        # Only the solver output is redirected.
        previous=fit.HERE
        try:
            fit.HERE=dest
            fit.train()
        finally:
            fit.HERE=previous
        candidate=read(dest/'candidate.json')
        original=read(HERE/'candidate.json')
        assert candidate==original and candidate['epoch']==baseline['epoch']
        candidate['margins']=POLICIES['selective'][1]
        write(dest/'rebuilt.json',candidate)
        expected=(GAME/'assets/firing_positions.json').read_bytes()
        assert (dest/'rebuilt.json').read_bytes()==expected==(HERE/'frozen.json').read_bytes()
        digest=hashlib.sha256(expected).hexdigest()
        assert digest==baseline['sha256']
        params=sum(len(layer[k]) for layer in candidate['layers'] for k in ['w','b'])
        info=read(dest/'fit.json')
        result=dict(seed=info['seed'],total=info['epochs'],epoch=info['selected'],sha256=digest,parameters=params,
                    train=info['train'],examples=info['examples'],dev=info['dev']['n'],match=True)
        print("REPRODUCED",result)
        write(HERE/'retrained.json',result)

if __name__=='__main__': verify()
