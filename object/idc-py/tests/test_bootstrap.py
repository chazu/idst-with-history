"""The files in object/boot/src are the specification: the output must be equal."""

import os
from pathlib import Path

import pytest

from idcpy import verify

FILES = verify.bootstrap_files()


@pytest.fixture(scope="session")
def sources(tmp_path_factory):
    root = Path(os.path.realpath(tmp_path_factory.mktemp("sources")))
    verify.extract_sources(root)
    return root


def test_finds_every_generated_file():
    assert len(FILES) == 85


@pytest.mark.parametrize("path, command", FILES, ids=[path.name for path, _ in FILES])
def test_output_is_identical(sources, path, command):
    assert verify.compile_bootstrap(sources, command) == path.read_text("latin-1")
