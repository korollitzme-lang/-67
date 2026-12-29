"""Проверка комплекта без доступа к сети. Python 3.9+, Node.js по желанию."""
from hashlib import sha256
from io import BytesIO
from pathlib import Path
import json
import re
import shutil
import subprocess
import xml.etree.ElementTree as ET
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SITE = ROOT / 'site'


def check(valid, message):
    if not valid:
        raise SystemExit('Ошибка — ' + str(message))


def check_archives():
    releases = set()
    sql = set()
    count = 0
    with ZipFile(ROOT / 'archives/originals.zip') as bundle:
        sums = bundle.read('SHA256SUMS.txt').decode().splitlines()
        check(len(sums) == 56, 'неполный список файлов')
        for record in sums:
            digest, name = record.split('  ', 1)
            data = bundle.read(name)
            check(sha256(data).hexdigest() == digest, name)
            if name.endswith('.sql'):
                sql.add(data)
            if not name.endswith('.zip'):
                continue
            count += 1
            releases.add(digest)
            with ZipFile(BytesIO(data)) as release:
                check(release.testzip() is None, name)
                sql.update(release.read(f) for f in release.namelist() if f.endswith('.sql'))
    check((count, len(releases)) == (44, 33), 'неполный набор сборок')
    saved = {p.read_bytes() for p in (ROOT / 'supabase/history').glob('*.sql*')}
    check(sql == saved and len(sql) == 17, 'состав SQL отличается от исходных файлов')
    print('Архивы и SQL проверены. 44 ZIP, 33 уникальных сборки, 17 редакций SQL.')


def check_site():
    page = (SITE / 'index.html').read_text(encoding='utf8')
    for name in re.findall(r'(?:src|href)="([^"]+)"', page):
        if not name.startswith(('https:', 'http:', '#', '$')):
            target = SITE / name.split('?')[0]
            check((target / 'index.html' if target.is_dir() else target).is_file(), name)
    guide = (SITE / 'pogony/index.html').read_text(encoding='utf8')
    canonical = re.search(r'<link rel="canonical" href="([^"]+)"', page).group(1)
    check(f'Sitemap: {canonical}sitemap.xml' in (SITE / 'robots.txt').read_text(), 'robots.txt')
    urls = {e.text for e in ET.parse(SITE / 'sitemap.xml').iterfind('.//{*}loc')}
    check(urls == {canonical, canonical+'pogony/'}, 'sitemap.xml')
    check('href="'+canonical+'pogony/"' in guide, 'адрес справочника')
    ET.parse(SITE / 'crest.svg')
    refs = set(re.findall(r'assets/[\w-]+\.svg', page))
    check(len(refs) == 39, 'ожидается 39 погон')
    check(refs == set(re.findall(r'assets/[\w-]+\.svg', guide)), 'погоны в справочнике')
    for name in refs:
        ET.parse(SITE / name)
    flags = (SITE / 'flags-data.js').read_text(encoding='utf8')
    countries = json.loads(flags.split('=', 1)[1].strip().rstrip(';'))
    check(len(countries) == 249, 'ожидается 249 кодов стран и территорий')
    config = (SITE / 'config.js').read_text(encoding='utf8')
    check(re.search(r"https://[a-z0-9-]+\.supabase\.co['\"]", config), 'адрес Supabase')
    check('sb_publishable_' in config and 'sb_secret_' not in config, 'тип ключа')
    for p in SITE.rglob('*'):
        check(p.suffix.lower() not in {'.sql', '.csv', '.zip', '.dump', '.env'}, p)
    print('Подключения файлов, адрес, 39 SVG и 249 кодов проверены.')
    if not shutil.which('node'):
        print('Проверка синтаксиса JavaScript пропущена. Node.js не найден.')
        return
    for p in sorted(SITE.glob('*.js')):
        subprocess.run(['node', '--check', str(p)], check=True)
    for attrs, code in re.findall(r'<script([^>]*)>(.*?)</script>', page, re.S | re.I):
        if 'src=' in attrs:
            continue
        if 'ld+json' in attrs:
            json.loads(code)
        else:
            subprocess.run(['node', '--check'], input=code, text=True, check=True)
    print('Синтаксис JavaScript проверен.')


if __name__ == '__main__':
    check_archives()
    check_site()
