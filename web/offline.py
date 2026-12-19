"""Pack the landing page, fonts and illustrations into one local HTML file."""
import base64
import re
from pathlib import Path

root = Path(__file__).resolve().parent
src = root / 'public'
doc = (src / 'index.html').read_text()
css = (src / 'style.css').read_text()
js = (src / 'lira.js').read_text()
theme = (src / 'theme.js').read_text()
assert '</script' not in theme.lower()
doc = doc.replace('<script src="/theme.js"></script>', '<script>\n' + theme + '\n</script>')
license_text = (src / 'assets/Onest-LICENSE.txt').read_text()
media = {'woff2':'font/woff2','png':'image/png','svg':'image/svg+xml','webp':'image/webp','jpg':'image/jpeg'}

def inline(path):
    raw = (src / path.lstrip('/')).read_bytes()
    mime = media[path.split('.')[-1]]
    return 'data:' + mime + ';base64,' + base64.b64encode(raw).decode('ascii')

doc = re.sub(r' *<meta (?:name="twitter:|property="og:)[^>]+>\n', '',doc)
doc = re.sub(r' *<link rel="(?:preload|canonical)"[^>]+>\n', '',doc)
doc = doc.replace('<link rel="stylesheet" href="/style.css">','<style>\n' + css + '\n</style>')
doc = doc.replace('<script src="/lira.js" defer></script>','')
doc = re.sub(r'/assets/[a-zA-Z0-9._-]+', lambda m:inline(m[0]), doc)
license_text += '\n' + (src / 'assets/licenses.txt').read_text()
license_text = license_text.replace('--','- -')
assert '</script' not in js.lower()
doc = doc.replace('</body>', '<!--\n'+license_text+'\n-->\n<script>\n'+js+'\n</script>\n</body>')
assert '/assets/' not in doc and 'src="/' not in doc
(root / 'Lira.html').write_text(doc)
