#!/usr/bin/env python3
"""One private stdin request, one sanitized stdout response; never follow redirects."""

import json
import socket
import sys
import urllib.error
import urllib.parse
import urllib.request


MAX_RESPONSE = 8 * 1024 * 1024


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def request(data):
    parsed = urllib.parse.urlsplit(data['url'])
    if parsed.scheme not in ('http', 'https') or not parsed.hostname or parsed.username is not None or parsed.password is not None:
        raise ValueError('invalid URL')
    body = data.get('body')
    req = urllib.request.Request(data['url'], data=None if body is None else body.encode('utf-8'),
                                 headers=data.get('headers', {}), method=data['method'])
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    timeout = data.get('timeout', 0)
    try:
        response = opener.open(req, timeout=timeout / 1000 if timeout > 0 else None)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        raw = response.read(MAX_RESPONSE + 1)
        if len(raw) > MAX_RESPONSE:
            raise ValueError('response too large')
        return {'status': response.status, 'responseText': raw.decode('utf-8', errors='replace')}


def main():
    try:
        result = request(json.loads(sys.stdin.readline()))
    except (TimeoutError, socket.timeout):
        result = {'error': 'timeout'}
    except urllib.error.URLError as error:
        result = {'error': 'timeout' if isinstance(error.reason, (TimeoutError, socket.timeout)) else 'network'}
    except Exception:
        result = {'error': 'network'}
    print(json.dumps(result, ensure_ascii=True), flush=True)


if __name__ == '__main__':
    main()
