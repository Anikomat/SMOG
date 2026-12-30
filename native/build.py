"""Build SMOG's optional numeric kernels from the local Godot 4.5.1 ABI."""
from pathlib import Path
import argparse
import os
import platform
import shutil
import subprocess
import tempfile

src = Path(__file__).resolve().parent
root = src.parent
windows = os.name == 'nt'
engine = root / 'work/engine/Godot_v4.5.1-stable_win64_console.exe'
if not windows:
    engine = shutil.which('godot') or 'godot'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--engine', default=engine)
parser.add_argument('--output', type=Path, default=root / 'godot/native')
parser.add_argument('--cc', default='zig' if windows else 'cc')
parser.add_argument('--windows-cc', help='additional MinGW compiler for Linux export hosts')
args = parser.parse_args()
if platform.system() not in ('Windows','Linux') or platform.machine().lower() not in ('x86_64','amd64'):
    raise SystemExit('Accelerator requires a single-precision x86_64 engine.')
engine = Path(shutil.which(str(args.engine)) or args.engine).resolve(strict=True)
version = subprocess.check_output([engine, '--version'], text=True)
if not version.strip().startswith('4.5.1.stable'):
    raise SystemExit('Use the Godot 4.5.1 editor for the extension ABI.')
args.output.mkdir(exist_ok=True, parents=True)
builds = [('windows' if windows else 'linux', args.cc)]
if not windows and args.windows_cc:
    builds.append(('windows', args.windows_cc))
cfg = ['[configuration]', 'entry_symbol = "smog_init"', 'compatibility_minimum = "4.5"', '', '[libraries]']
with tempfile.TemporaryDirectory() as tmp:
    subprocess.run([engine, '--headless', '--dump-gdextension-interface'], cwd=tmp, check=True)
    for system, compiler in builds:
        cc = [compiler]
        if Path(compiler).stem == 'zig':
            cc.extend(['cc','-target','x86_64-windows-gnu' if system=='windows' else 'x86_64-linux-gnu'])
        filename = 'smog.dll' if system == 'windows' else 'libsmog.so'
        flags = ['-O3','-std=c11','-shared','-ffp-contract=off','-fno-strict-aliasing',
                 '-fvisibility=hidden','-Wall','-Wextra','-Werror','-I',tmp]
        if system=='linux':
            flags.append('-fPIC')
        elif Path(compiler).stem!='zig':
            flags.append('-static-libgcc')
        flags.append('-s')
        subprocess.run([*cc, *flags, *sorted(src.glob('*.c')), '-lm','-o',Path(tmp)/filename],check=True)
        shutil.copy2(Path(tmp)/filename, args.output/filename)
        cfg.append(f'{system}.x86_64 = "res://native/{filename}"')
        print('Built',args.output/filename)
(args.output/'smog.gdextension').write_text('\n'.join(cfg)+'\n',encoding='utf-8')
