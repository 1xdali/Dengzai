import base64
import email.utils
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlsplit

archive, output = map(Path, sys.argv[1:3])
signature, base, version, build = sys.argv[3:]
if len(base64.b64decode(signature, validate=True)) != 64:
    sys.exit('Invalid Sparkle archive signature')
base = base.rstrip('/')
url = urlsplit(base)
if not ((url.scheme == 'https' or (url.scheme == 'http' and url.hostname == '127.0.0.1'))
        and url.hostname and not url.username and not url.password and not url.query and not url.fragment):
    sys.exit('Invalid update archive base URL')

namespace = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
ET.register_namespace('sparkle', namespace)


def sparkle(name):
    return f'{{{namespace}}}{name}'


root = ET.Element('rss', version='2.0')
channel = ET.SubElement(root, 'channel')
ET.SubElement(channel, 'title').text = '灯仔'
item = ET.SubElement(channel, 'item')
ET.SubElement(item, 'title').text = f'灯仔 {version}'
ET.SubElement(item, 'pubDate').text = email.utils.formatdate(usegmt=True)
ET.SubElement(item, sparkle('version')).text = build
ET.SubElement(item, sparkle('shortVersionString')).text = version
ET.SubElement(item, sparkle('minimumSystemVersion')).text = '13.0'
ET.SubElement(item, 'enclosure', {
    'url': f'{base}/{archive.name}', 'length': str(archive.stat().st_size),
    'type': 'application/octet-stream', sparkle('edSignature'): signature,
})
ET.ElementTree(root).write(output, encoding='utf-8', xml_declaration=True)
