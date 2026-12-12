#!/usr/bin/env python3

import base64
import gzip
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True

spec = importlib.util.spec_from_file_location('download_project', ROOT / 'scripts/download-project.py')
download_project = importlib.util.module_from_spec(spec)
spec.loader.exec_module(download_project)

INI = (
    b'cmake_minimum_required(VERSION 3.16)\n'
    b'include($ENV{IDF_PATH}/tools/cmake/project.cmake)\n'
    b'project(demo)\n'
)

FILES = {
    'CMakeLists.txt': INI,
    'main/CMakeLists.txt': b'idf_component_register(SRCS "app.c" INCLUDE_DIRS ".")\n',
    'main/app.c': b'void app_main(void) {}\n',
    'components/foo/foo.c': b'library',
    'components/foo/CMakeLists.txt': b'idf_component_register(SRCS "foo.c")\n',
    'sdkconfig.defaults': b'CONFIG_IDF_TARGET="esp32s3"\n',
    'partitions.csv': b'nvs, data, nvs, , 0x6000\n',
}


def zip_bytes(files):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, 'w', zipfile.ZIP_DEFLATED) as archive:
        for name, content in files.items():
            archive.writestr(name, content)
    return buffer.getvalue()


def tar_bytes(files):
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode='w:gz') as archive:
        for name, content in files.items():
            info = tarfile.TarInfo(name)
            info.size = len(content)
            archive.addfile(info, io.BytesIO(content))
    return buffer.getvalue()


class Handler(BaseHTTPRequestHandler):
    routes = {}

    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path == '/redirect':
            self.send_response(302)
            self.send_header('Location', '/project.zip')
            self.end_headers()
            return
        if self.path == '/bad-redirect':
            self.send_response(302)
            self.send_header('Location', 'file:///etc/passwd')
            self.end_headers()
            return
        if self.path == '/large':
            self.send_response(200)
            self.end_headers()
            try:
                for _ in range(50 * 16):
                    self.wfile.write(b'x' * 65536)
                self.wfile.write(b'x')
            except (BrokenPipeError, ConnectionResetError):
                pass
            return
        content = self.routes.get(self.path)
        if content is None:
            self.send_error(404)
            return
        self.send_response(200)
        self.end_headers()
        self.wfile.write(content)


class ProjectTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        Handler.routes = {'/project.zip': zip_bytes(FILES), '/project.tar.gz': tar_bytes(FILES)}
        cls.server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()
        cls.base_url = f'http://127.0.0.1:{cls.server.server_port}'

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.thread.join()
        cls.server.server_close()

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def prepare(self, inputs):
        event = self.root / 'event.json'
        event.write_text(json.dumps({'inputs': inputs}), encoding='utf-8')
        workflow = (ROOT / '.github/workflows/idf-compile.yml').read_text(encoding='utf-8')
        step = workflow.split('      - name: Prepare project\n', 1)[1]
        script = step.split('        run: |\n', 1)[1].split('\n      - name:', 1)[0]
        script = '\n'.join(line[10:] for line in script.splitlines())
        output = self.root / 'github-output'
        output.write_text('', encoding='utf-8')
        env = dict(os.environ, GITHUB_EVENT_PATH=str(event), GITHUB_WORKSPACE=str(self.root),
                   GITHUB_OUTPUT=str(output), DEFAULT_IDF_VERSION='v6.0.2')
        return subprocess.run(
            ['bash', '-c', script],
            cwd=ROOT,
            env=env,
            text=True,
            encoding='utf-8',
            errors='replace',
            capture_output=True,
        )

    def outputs(self):
        return (self.root / 'github-output').read_text(encoding='utf-8')

    def test_complete_zip_tar_and_redirect(self):
        for endpoint in ('/project.zip', '/project.tar.gz', '/redirect'):
            with self.subTest(endpoint=endpoint), tempfile.TemporaryDirectory(dir=self.root) as temp:
                target = Path(temp) / 'project'
                archive = Path(temp) / 'archive'
                download_project.download(self.base_url + endpoint, archive)
                download_project.extract(archive, target)
                for name, content in FILES.items():
                    self.assertEqual((target / name).read_bytes(), content)
                self.assertFalse((target / 'main/main.c').exists())

    def test_single_top_level_folder_is_unwrapped(self):
        wrapped = {f'repo-main/{name}': content for name, content in FILES.items()}
        for archive_bytes in (zip_bytes(wrapped), tar_bytes(wrapped)):
            with self.subTest(kind=archive_bytes[:2]), tempfile.TemporaryDirectory(dir=self.root) as temp:
                archive = Path(temp) / 'archive'
                archive.write_bytes(archive_bytes)
                target = Path(temp) / 'project'
                download_project.extract(archive, target)
                for name, content in FILES.items():
                    self.assertEqual((target / name).read_bytes(), content)
                self.assertFalse((target / 'repo-main').exists())

        with tempfile.TemporaryDirectory(dir=self.root) as temp:
            archive = Path(temp) / 'archive'
            archive.write_bytes(zip_bytes({'CMakeLists.txt': INI, 'lib/x/a.h': b'a', 'lib/y/b.h': b'b'}))
            target = Path(temp) / 'project'
            download_project.extract(archive, target)
            self.assertEqual((target / 'lib/x/a.h').read_bytes(), b'a')

    def test_workflow_prefers_url(self):
        result = self.prepare({
            'project_url': self.base_url + '/project.zip',
            'encoded_main': 'invalid',
            'artifact_password': 'password',
        })
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / 'project/main/app.c').read_bytes(), FILES['main/app.c'])

    def test_url_failure_does_not_fall_back(self):
        url = self.base_url + '/missing?token=private'
        result = self.prepare({
            'project_url': url,
            'encoded_main': base64.b64encode(b'valid').decode(),
            'artifact_password': 'password',
        })
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('HTTP 404', result.stderr)
        self.assertNotIn(url, result.stderr + result.stdout)
        self.assertFalse((self.root / 'project').exists())

    def test_base64_fallback_and_missing_inputs(self):
        inputs = {
            'encoded_main': base64.b64encode(b'void app_main(void) {}').decode(),
            'encoded_sdkconfig': base64.b64encode(b'CONFIG_LOG_DEFAULT_LEVEL_INFO=y\n').decode(),
            'artifact_password': 'password',
        }
        result = self.prepare(inputs)
        self.assertEqual(result.returncode, 0, result.stderr)
        project = self.root / 'project'
        self.assertEqual((project / 'main/main.c').read_bytes(), b'void app_main(void) {}')
        self.assertIn(b'project(firmware)', (project / 'CMakeLists.txt').read_bytes())
        self.assertIn(b'"main.c"', (project / 'main/CMakeLists.txt').read_bytes())
        self.assertTrue((project / 'sdkconfig.defaults').exists())
        self.assertIn('target=esp32\n', self.outputs())

        with tempfile.TemporaryDirectory(dir=self.root) as temp:
            previous = self.root
            self.root = Path(temp)
            try:
                result = self.prepare(dict(inputs, main_file='main.cpp', target='esp32s3',
                                           idf_version='v5.4.1'))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertTrue((self.root / 'project/main/main.cpp').exists())
                self.assertIn('target=esp32s3\n', self.outputs())
                self.assertIn('idf_version=v5.4.1\n', self.outputs())
            finally:
                self.root = previous

        inputs['encoded_main'] = ''
        result = self.prepare(inputs)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Missing Base64 project inputs', result.stderr)

    def test_workflow_rejects_invalid_inputs(self):
        main = base64.b64encode(b'void app_main(void) {}').decode()
        manifest = lambda text: base64.b64encode(text).decode()
        cases = [
            {'encoded_main': main, 'main_file': '../evil.c'},
            {'encoded_main': main, 'target': 'esp8266'},
            {'encoded_main': main, 'target': 'esp32; rm -rf /'},
            {'encoded_main': main, 'idf_version': 'v5.4.1; echo'},
            {'encoded_main': main, 'encoded_manifest': manifest(b'dependencies:\n  foo:\n    git: https://x/y.git\n')},
            {'encoded_main': main, 'encoded_manifest': manifest(b'dependencies:\n  foo:\n    path: ../foo\n')},
            {'encoded_main': main, 'encoded_manifest': manifest(b'dependencies:\n  foo:\n    override_path: /x\n')},
        ]
        for index, inputs in enumerate(cases):
            with self.subTest(inputs=inputs), tempfile.TemporaryDirectory(dir=self.root) as temp:
                previous = self.root
                self.root = Path(temp)
                try:
                    result = self.prepare(dict(inputs, artifact_password='password'))
                finally:
                    self.root = previous
                self.assertNotEqual(result.returncode, 0, result.stdout)

        ok = manifest(b'dependencies:\n  espressif/led_strip: "^3"\n  idf: ">=5.0"\n')
        result = self.prepare({'encoded_main': main, 'encoded_manifest': ok, 'artifact_password': 'password'})
        self.assertEqual(result.returncode, 0, result.stderr)

        Handler.routes['/not-idf.zip'] = zip_bytes({'CMakeLists.txt': b'add_executable(x x.c)\n'})
        with tempfile.TemporaryDirectory(dir=self.root) as temp:
            previous = self.root
            self.root = Path(temp)
            try:
                result = self.prepare({'project_url': self.base_url + '/not-idf.zip',
                                       'artifact_password': 'password'})
            finally:
                self.root = previous
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('project()', result.stderr)

    def test_rejects_unsafe_archives(self):
        link = zipfile.ZipInfo('src/link')
        link.create_system = 3
        link.external_attr = (0o120777 << 16)
        symlink = io.BytesIO()
        with zipfile.ZipFile(symlink, 'w') as archive:
            archive.writestr('CMakeLists.txt', INI)
            archive.writestr(link, '../../outside')

        tar_link = io.BytesIO()
        with tarfile.open(fileobj=tar_link, mode='w:gz') as archive:
            info = tarfile.TarInfo('CMakeLists.txt')
            info.size = len(INI)
            archive.addfile(info, io.BytesIO(INI))
            info = tarfile.TarInfo('link')
            info.type = tarfile.LNKTYPE
            info.linkname = 'CMakeLists.txt'
            archive.addfile(info)

        cases = [
            zip_bytes({'CMakeLists.txt': INI, '../escape': b'bad'}),
            zip_bytes({'CMakeLists.txt': INI, 'C:/escape': b'bad'}),
            tar_bytes({'CMakeLists.txt': INI, '/escape': b'bad'}),
            zip_bytes({'CMakeLists.txt': INI, 'src': b'file', 'src/main.cpp': b'bad'}),
            zip_bytes({'wrapper/CMakeLists.txt': INI, 'other/x.h': b'a'}),
            symlink.getvalue(),
            tar_link.getvalue(),
        ]
        for index, content in enumerate(cases):
            with self.subTest(index=index):
                archive = self.root / f'bad-{index}'
                archive.write_bytes(content)
                with self.assertRaises(download_project.ProjectError):
                    download_project.extract(archive, self.root / f'project-{index}')
        self.assertFalse((self.root / 'escape').exists())

    def test_limits_and_invalid_protocol(self):
        archive = self.root / 'archive'
        with self.assertRaisesRegex(download_project.ProjectError, '50 MiB'):
            download_project.download(self.base_url + '/large', archive)
        with self.assertRaisesRegex(download_project.ProjectError, 'HTTP or HTTPS'):
            download_project.download('file:///etc/passwd', archive)
        with self.assertRaises(download_project.ProjectError):
            download_project.download(self.base_url + '/bad-redirect', archive)

        header = tarfile.TarInfo('large')
        header.size = 200 * 1024 * 1024 + 1
        archive.write_bytes(gzip.compress(header.tobuf()))
        with self.assertRaisesRegex(download_project.ProjectError, '200 MiB'):
            download_project.extract(archive, self.root / 'project')

        archive.write_bytes(zip_bytes({'CMakeLists.txt': INI, 'large': b'1234'}))
        with patch.object(download_project, 'MAX_EXTRACTED', len(INI) + 3):
            with self.assertRaisesRegex(download_project.ProjectError, '200 MiB'):
                download_project.extract(archive, self.root / 'project')
        with patch.object(download_project, 'MAX_EXTRACTED', len(INI) + 4):
            download_project.extract(archive, self.root / 'project')


if __name__ == '__main__':
    unittest.main()
