"""object/boot must be current, and it must be sufficient to build idc1."""

import shutil

import pytest

from idcpy.newboot import BootBuilder, newboot
from idcpy.selfhost import NativeBuilder


def test_bootstrap_is_current(tmp_path):
    assert newboot(tmp_path, write=False) == [], 'run "mise run newboot"'


@pytest.mark.skipif(shutil.which("cc") is None, reason="there is no C compiler")
def test_idc1_from_bootstrap_compiles_its_sources(tmp_path):
    boot = BootBuilder(tmp_path / "boot")
    assert "warning:" not in boot.system()
    native = NativeBuilder(tmp_path / "by-idc1", boot.directory)
    native.generate_all()
    assert len(native.commands) == 85
    assert native.differences() == []
