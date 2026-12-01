#!/usr/bin/env python3
"""Serve a directory over HTTPS for OTA updates (version.json + firmware images)."""
import argparse
import functools
import http.server
import ssl
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dir', default=str(ROOT / 'images'), help='directory to serve')
    parser.add_argument('--port', type=int, default=8070)
    parser.add_argument('--cert', default=str(ROOT / 'certs' / 'server_cert.pem'))
    parser.add_argument('--key', default=str(ROOT / 'certs' / 'server_key.pem'))
    args = parser.parse_args()

    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=args.dir)
    httpd = http.server.ThreadingHTTPServer(('0.0.0.0', args.port), handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(certfile=args.cert, keyfile=args.key)
    httpd.socket = context.wrap_socket(httpd.socket, server_side=True)

    print(f'Serving {args.dir} at https://0.0.0.0:{args.port}/', flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()


if __name__ == '__main__':
    main()
