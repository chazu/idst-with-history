"""The C files of the 2008 bootstrap are the specification: the output must be equal."""

import os
from pathlib import Path

import pytest

from idcpy import verify


@pytest.fixture(scope="session")
def root(tmp_path_factory):
    root = Path(os.path.realpath(tmp_path_factory.mktemp("sources")))
    verify.extract_sources(root)
    return root


def test_output_is_identical(root):
    files = verify.bootstrap_files(root)
    assert len(files) == 85
    assert [
        path.name
        for path, command in files
        if verify.compile_bootstrap(root, command) != path.read_text("latin-1")
    ] == []
