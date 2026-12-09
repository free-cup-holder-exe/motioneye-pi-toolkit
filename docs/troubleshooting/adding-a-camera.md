# Adding a camera fails, hangs or accepts a wrong password

## Symptoms

When you add a **Network Camera** or **Simple MJPEG Camera** in motionEye:

- The dialog keeps waiting for minutes, then shows only a generic error (`http://` cameras, and `https://` cameras on 0.44.0).
- Right after adding a working MJPEG camera, the log shows `Exception in callback test_mjpeg_url.<locals>.on_response()`.
- Adding an `rtsp://` camera takes about 2 minutes and then says "failed to connect to rtsp netcam". The log shows `on_connect() missing 1 required positional argument: 'f'`.
- An `rtsp://` camera is found with any password, listed as "(unknown) RTSP/TCP Camera", and then only shows a grey picture.
- An `https://` camera that you can open in a browser is refused. On 0.44.0 the dialog keeps waiting, as above. Later versions show an error that contains `wrong version number`, a connection error, or `self-signed certificate`.

## Why it happens

motionEye checks a camera's URL before it adds the camera. That check has bugs, most of them in 0.43 and 0.44, that hide the real problem or refuse a camera that works:

| Symptom | Cause | Fixed by |
|---|---|---|
| dialog keeps waiting | the `http://` check does not handle connection errors, so it never answers. After 5 minutes the browser gives up and shows "An error occurred". | [#3443](https://github.com/motioneye-project/motioneye/pull/3443) |
| traceback after a working camera | the camera was found from its headers, but the check keeps reading the endless stream until its 10 s timeout, and that timeout is not handled. Harmless. Raising `remote_request_timeout` only makes it read longer. | [#3443](https://github.com/motioneye-project/motioneye/pull/3443) |
| RTSP takes 2 minutes | the 10 s timeout crashes, so the dialog waits until the operating system gives up the connection | [#3444](https://github.com/motioneye-project/motioneye/pull/3444) |
| any RTSP password accepted | for cameras with a Basic login the password is never sent, so it is never checked. motion then fails to log in. Digest logins are not checked at all. | [#3445](https://github.com/motioneye-project/motioneye/pull/3445) (Basic only, and only for cameras that ask for the login on the first request) |
| `https://` URL without a port: `wrong version number`, or a connection error | the check asks port 80, not 443, when the URL has no port (0.44.0 and 0.45.0b1). Only the check does this; a camera that is already added is not affected. | [#3590](https://github.com/motioneye-project/motioneye/pull/3590). Until you have it, type the port: `https://CAMERA:443/PATH` |
| `self-signed certificate` | the check verifies the camera's certificate. Up to 0.44 the `validate_certs false` option turned that off; in 0.45 the option is gone ([#3476](https://github.com/motioneye-project/motioneye/pull/3476)) | [#3590](https://github.com/motioneye-project/motioneye/pull/3590): a "Verify certificate" switch in the dialog. Until you have it, see [Fix](#fix) |

All four are merged into motionEye's `dev` branch for 0.45.0 (see [upstream fixes](../upstream-fixes.md)). #3443 to #3445 are also in the 0.45.0b1 pre-release; #3590 is not. For the first four rows, the camera itself is usually unreachable, not HTTP, or the password is wrong. For the two `https://` rows the camera is fine: the check asks the wrong port, or does not accept the certificate. The checks below find out which.

On motionEye 0.43, a password with special characters such as `#` also broke motion's connection to the camera. 0.44.0 fixed that ([#3296](https://github.com/motioneye-project/motioneye/pull/3296)). For a camera added under 0.43, enter its password again after upgrading, so 0.44 stores it in the fixed form.

## Check

Run these on the computer that runs motionEye, so you test the same network path. Replace the URL with your camera's. If the camera needs a login, add `--anyauth -u 'USER:PASSWORD'`; curl then picks Basic or Digest itself.

**`http://` camera (MJPEG or JPEG):**

```sh
curl -sS -o /dev/null --max-time 3 -w 'HTTP %{http_code}, %{content_type}\n' 'http://CAMERA:PORT/PATH'
```

| You see | Meaning |
|---|---|
| `curl: (28) Operation timed out ...`, then `HTTP 200, multipart/x-mixed-replace; ...` | A working MJPEG stream. The timeout is normal: the stream never ends. |
| `HTTP 200, image/jpeg` | A camera that sends single pictures. Add it as a Network Camera; the Simple MJPEG Camera type does not accept it. |
| `HTTP 401` | Wrong user name or password. |
| `HTTP 404` | Wrong path. |
| `curl: (7) Failed to connect ...` | Nothing listens there: the camera is off, the IP or port is wrong, or a firewall blocks it. |
| `curl: (6) Could not resolve host` | The host name is mistyped, or DNS does not know it. |
| `curl: (28) Connection timed out` | The host does not answer at all. |
| `curl: (1) Received HTTP/0.9 when not allowed` | The camera does not speak HTTP, for example `rpicam-vid --listen -o tcp://`. See the [MJPEG bridge guide](../howto/csi-camera-mjpeg-bridge.md). |

**`https://` camera:** the same command with the `https://` URL (add the port if the camera does not use 443):

```sh
curl -sS -o /dev/null --max-time 3 -w 'HTTP %{http_code}, %{content_type}\n' 'https://CAMERA/PATH'
```

The answers of the table above apply, and these come on top:

| You see | Meaning |
|---|---|
| `curl: (60) SSL certificate problem: self-signed certificate` | The camera uses a certificate it made itself. Add `-k` to the command to test the rest without the certificate check. Older systems write `self signed certificate`. |
| `curl: (60) SSL: no alternative certificate subject name matches target ...` | The certificate is trusted, but it is issued for another name or address than the one in your URL. |
| `curl: (35) ... wrong version number` | That port speaks plain HTTP, not HTTPS. Use `http://`, or the camera's HTTPS port. |
| with `-k`: `HTTP 200, image/jpeg`, or a timeout and then `HTTP 200, multipart/x-mixed-replace; ...` | The camera works over HTTPS. Only its certificate stands in the way. |

To see which name or address the certificate is issued for:

```sh
openssl s_client -connect CAMERA:443 </dev/null 2>/dev/null | openssl x509 -noout -subject -ext subjectAltName
```

**`rtsp://` camera:**

```sh
curl -sS -o /dev/null --max-time 5 -w 'RTSP %{http_code}\n' --anyauth -u 'USER:PASSWORD' 'rtsp://CAMERA:554/PATH'
```

| You see | Meaning |
|---|---|
| `RTSP 200` | The camera answers. Many cameras don't ask for a login on this request, so it doesn't prove the password is right. |
| `RTSP 401` | Wrong user name or password. |
| `curl: (7) Failed to connect ...` | Nothing listens there. |
| `curl: (28) Connection timed out` | The host does not answer. |

## Fix

Fix what the check shows: switch the camera on, correct the address, port, path or password, or put a real HTTP server in front of a stream that is not HTTP. Then add the camera again.

**An `https://` camera with a self-signed certificate.** In every case, type the port in the URL (`https://CAMERA:443/PATH`) until #3590 is in your version.

- **motionEye 0.44.0 and older:** add the line `validate_certs false` to `/etc/motioneye/motioneye.conf` and restart motionEye. This turns the check off for every HTTPS connection motionEye makes.
- **motionEye 0.45 before #3590** (the 0.45.0b1 pre-release, and dev builds from before 9 December 2026): that option is gone, so the system motionEye runs on has to trust the camera's certificate, and the camera has to be added by the name or address the certificate is issued for. On Raspberry Pi OS or Debian, as root:

  ```sh
  # 1. if the certificate is issued for a name (see Check), make that name known
  echo 'CAMERA-IP NAME' >> /etc/hosts
  # 2. add the certificate to the trusted ones
  openssl s_client -connect NAME:443 -servername NAME </dev/null 2>/dev/null | openssl x509 -outform PEM > /usr/local/share/ca-certificates/camera.crt
  update-ca-certificates
  # 3. restart motionEye, then add the camera as https://NAME:443/PATH
  systemctl restart motioneye
  ```

  We tried each step on Debian 13 with a dev build: with only the hosts entry, or only the trusted certificate, the camera is refused; with both it is accepted. We did not try it on the 0.45.0b1 pre-release, which still makes this connection through curl.

  Two things to know. The whole system then trusts that certificate, not only motionEye. And if the top of `/etc/hosts` says the file is managed by cloud-init, as on a fresh Raspberry Pi OS 13 install, a line added there is gone after the next boot: put it into the file that note names (`/etc/cloud/templates/hosts.debian.tmpl`) as well. We have not tried that part.

  To undo: remove the line from `/etc/hosts` (and from that template, if you put it there), delete `/usr/local/share/ca-certificates/camera.crt`, and run `update-ca-certificates --fresh`.
- **With #3590** (dev builds from 9 December 2026 on, and 0.45.0 once it is out): turn off "Verify certificate" in the Add Camera dialog. The switch shows once the URL starts with `https://`. It applies to the test in the dialog only and is not saved.

## Verify

- The camera shows a live picture in motionEye within a few seconds of adding it.
- The motion log has no `Unauthorized` or `401` lines for that camera.

## Limits

- `curl` checks whether the camera answers, not the stream format. motion can still fail on a camera that `curl` reaches, for example with an unusual codec.
- For `rtsp://`, curl asks with `OPTIONS *`, not with the camera's path, so it checks the host, port and login, but not the path. motionEye's own check sends the full URL.
- The certificate matters only when a camera is added. Afterwards motion fetches the stream, and motion (4.7.1) showed the picture of a self-signed HTTPS camera without checking its certificate. So cameras that are already added keep working after an upgrade to 0.45.
- A Simple MJPEG Camera is loaded by your browser, not by motionEye. With a self-signed certificate it shows no picture until the browser trusts that certificate too.
- With "Verify certificate" off, or `validate_certs false`, the login you type is sent to a camera whose identity was not checked. The connection is still encrypted.
- Some cameras only ask for a login on a later request (`DESCRIBE`). For those, neither this check nor motionEye's own check can tell a wrong password; only the grey picture and the `401` lines in motion's log show it.
