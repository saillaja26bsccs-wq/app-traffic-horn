/**
 * HonkLess Web Bridge — real MediaDevices microphone capture, browser
 * Permissions API queries, Geolocation API, and Google Maps JavaScript API.
 *
 * Privacy guarantees:
 * - No audio is recorded, saved, uploaded, or transcribed.
 * - Short-lived normalized PCM float samples in [-1, 1] are handed directly to
 *   Dart's pure RelativeNoiseEstimator and immediately discarded.
 * - Microphone tracks and AudioContext are stopped and closed on stop().
 * - No fake or dummy readings are ever generated.
 */
(function (global) {
  'use strict';

  var audioState = {
    stream: null,
    ctx: null,
    source: null,
    analyser: null,
    timerId: null,
    floatBuffer: null,
    byteBuffer: null,
    active: false,
    generation: 0,
    lastErrorCode: null,
    lastErrorMessage: null,
  };

  var mapsState = {
    loadPromise: null,
    loadedKey: null,
    authFailed: false,
    authErrorMessage: null,
    onAuthFailure: null,
    instances: {},
  };

  function isSecure() {
    if (typeof global.isSecureContext === 'boolean') {
      return global.isSecureContext;
    }
    var proto = global.location && global.location.protocol;
    var host = global.location && global.location.hostname;
    return proto === 'https:' || host === 'localhost' || host === '127.0.0.1';
  }

  function hasMediaDevices() {
    return Boolean(
      global.navigator &&
        global.navigator.mediaDevices &&
        typeof global.navigator.mediaDevices.getUserMedia === 'function'
    );
  }

  function hasGeolocation() {
    return Boolean(global.navigator && global.navigator.geolocation);
  }

  function queryPermissionState(name) {
    return new Promise(function (resolve) {
      if (
        !global.navigator ||
        !global.navigator.permissions ||
        typeof global.navigator.permissions.query !== 'function'
      ) {
        resolve('unsupported');
        return;
      }
      try {
        global.navigator.permissions
          .query({ name: name })
          .then(function (status) {
            resolve(status && status.state ? String(status.state) : 'unsupported');
          })
          .catch(function () {
            // Safari and some mobile WebViews reject 'microphone'.
            resolve('unsupported');
          });
      } catch (_) {
        resolve('unsupported');
      }
    });
  }

  function mapAudioError(err) {
    var name = err && err.name ? String(err.name) : '';
    var msg = err && err.message ? String(err.message) : '';
    if (name === 'NotAllowedError' || name === 'PermissionDeniedError') {
      return {
        code: 'denied',
        message:
          'Microphone permission was denied in your browser. Tap the lock/site-info icon in the address bar, allow Microphone access, and try again.',
      };
    }
    if (name === 'NotFoundError' || name === 'DevicesNotFoundError') {
      return {
        code: 'unavailable',
        message:
          'No microphone device was found on this device or browser.',
      };
    }
    if (name === 'NotReadableError' || name === 'TrackStartError') {
      return {
        code: 'busy',
        message:
          'The microphone could not be started because it may be in use by another app or tab. Close other audio apps and try again.',
      };
    }
    if (name === 'SecurityError') {
      return {
        code: 'insecure',
        message:
          'Microphone access requires HTTPS (or localhost). Open HonkLess using an https:// URL.',
      };
    }
    if (name === 'AbortError') {
      return {
        code: 'error',
        message:
          'Microphone startup was interrupted. Please tap Start monitoring again.',
      };
    }
    return {
      code: 'error',
      message: msg
        ? 'Could not open microphone: ' + msg
        : 'Could not open microphone (' + (name || 'unknown error') + ').',
    };
  }

  function cleanupAudio() {
    if (audioState.timerId !== null) {
      global.clearInterval(audioState.timerId);
      audioState.timerId = null;
    }
    if (audioState.source) {
      try {
        audioState.source.disconnect();
      } catch (_) {}
      audioState.source = null;
    }
    if (audioState.analyser) {
      try {
        audioState.analyser.disconnect();
      } catch (_) {}
      audioState.analyser = null;
    }
    if (audioState.stream) {
      try {
        var tracks = audioState.stream.getTracks();
        for (var i = 0; i < tracks.length; i++) {
          tracks[i].onended = null;
          tracks[i].stop();
        }
      } catch (_) {}
      audioState.stream = null;
    }
    if (audioState.ctx) {
      try {
        if (audioState.ctx.state !== 'closed') {
          audioState.ctx.close();
        }
      } catch (_) {}
      audioState.ctx = null;
    }
    audioState.floatBuffer = null;
    audioState.byteBuffer = null;
    audioState.active = false;
  }

  function acquireMicStream() {
    // Prefer raw ambient audio without voice processing so traffic/horn
    // levels are not aggressively suppressed on Android Chrome.
    var preferred = {
      audio: {
        echoCancellation: false,
        noiseSuppression: false,
        autoGainControl: false,
      },
      video: false,
    };
    return global.navigator.mediaDevices.getUserMedia(preferred).catch(function (err) {
      var name = err && err.name ? String(err.name) : '';
      if (name === 'OverconstrainedError' || name === 'TypeError') {
        return global.navigator.mediaDevices.getUserMedia({
          audio: true,
          video: false,
        });
      }
      throw err;
    });
  }

  function startAudio(onSamples, onError) {
    return new Promise(function (resolve) {
      audioState.lastErrorCode = null;
      audioState.lastErrorMessage = null;

      if (audioState.active) {
        resolve(JSON.stringify({ ok: true, code: 'started', message: '' }));
        return;
      }

      if (!isSecure()) {
        var secMsg =
          'Microphone access requires HTTPS (or localhost). Open this app over https:// on your mobile browser.';
        audioState.lastErrorCode = 'insecure';
        audioState.lastErrorMessage = secMsg;
        resolve(JSON.stringify({ ok: false, code: 'insecure', message: secMsg }));
        return;
      }

      if (!hasMediaDevices()) {
        var unsupMsg =
          'Your browser does not support MediaDevices.getUserMedia microphone capture. Use a modern mobile browser such as Chrome or Safari.';
        audioState.lastErrorCode = 'unavailable';
        audioState.lastErrorMessage = unsupMsg;
        resolve(JSON.stringify({ ok: false, code: 'unavailable', message: unsupMsg }));
        return;
      }

      var AudioCtx = global.AudioContext || global.webkitAudioContext;
      if (!AudioCtx) {
        var ctxMsg =
          'Web Audio API is not supported in this browser, so live noise levels cannot be measured.';
        audioState.lastErrorCode = 'unavailable';
        audioState.lastErrorMessage = ctxMsg;
        resolve(JSON.stringify({ ok: false, code: 'unavailable', message: ctxMsg }));
        return;
      }

      var myGen = ++audioState.generation;

      // Create AudioContext immediately inside the user gesture for Android
      // Chrome / iOS Safari autoplay policies.
      var ctx;
      try {
        ctx = new AudioCtx();
        if (ctx.state === 'suspended' && typeof ctx.resume === 'function') {
          ctx.resume().catch(function () {});
        }
      } catch (err) {
        var mappedCtx = mapAudioError(err);
        audioState.lastErrorCode = mappedCtx.code;
        audioState.lastErrorMessage = mappedCtx.message;
        resolve(JSON.stringify({ ok: false, code: mappedCtx.code, message: mappedCtx.message }));
        return;
      }

      acquireMicStream()
        .then(function (stream) {
          if (myGen !== audioState.generation) {
            // stop() ran while the browser permission dialog was open.
            try {
              stream.getTracks().forEach(function (t) { t.stop(); });
            } catch (_) {}
            try {
              if (ctx.state !== 'closed') ctx.close();
            } catch (_) {}
            resolve(JSON.stringify({ ok: false, code: 'cancelled', message: 'Microphone startup was cancelled.' }));
            return;
          }

          if (ctx.state === 'suspended' && typeof ctx.resume === 'function') {
            ctx.resume().catch(function () {});
          }

          var source = ctx.createMediaStreamSource(stream);
          var analyser = ctx.createAnalyser();
          analyser.fftSize = 2048;
          analyser.smoothingTimeConstant = 0;
          source.connect(analyser);

          audioState.ctx = ctx;
          audioState.stream = stream;
          audioState.source = source;
          audioState.analyser = analyser;
          audioState.active = true;

          var tracks = stream.getAudioTracks ? stream.getAudioTracks() : stream.getTracks();
          for (var i = 0; i < tracks.length; i++) {
            tracks[i].onended = function () {
              if (!audioState.active || myGen !== audioState.generation) return;
              cleanupAudio();
              if (typeof onError === 'function') {
                onError('ended', 'Microphone stopped unexpectedly (permission revoked or device disconnected).');
              }
            };
          }

          var supportsFloat = typeof analyser.getFloatTimeDomainData === 'function';
          if (supportsFloat) {
            audioState.floatBuffer = new Float32Array(analyser.fftSize);
          } else {
            audioState.byteBuffer = new Uint8Array(analyser.fftSize);
          }

          // Sample real microphone PCM buffers every 100 ms (10 Hz); Dart's
          // RelativeNoiseEstimator handles EMA smoothing and 0.5–1 Hz emission.
          audioState.timerId = global.setInterval(function () {
            if (!audioState.active || myGen !== audioState.generation || !audioState.analyser) {
              return;
            }
            if (audioState.ctx && audioState.ctx.state === 'suspended' && typeof audioState.ctx.resume === 'function') {
              audioState.ctx.resume().catch(function () {});
            }
            try {
              var out;
              if (supportsFloat && audioState.floatBuffer) {
                audioState.analyser.getFloatTimeDomainData(audioState.floatBuffer);
                out = audioState.floatBuffer;
              } else if (audioState.byteBuffer) {
                audioState.analyser.getByteTimeDomainData(audioState.byteBuffer);
                var converted = new Float32Array(audioState.byteBuffer.length);
                for (var j = 0; j < audioState.byteBuffer.length; j++) {
                  converted[j] = (audioState.byteBuffer[j] - 128) / 128.0;
                }
                out = converted;
              }
              if (out && typeof onSamples === 'function') {
                onSamples(Array.prototype.slice.call(out));
              }
            } catch (sampleErr) {
              cleanupAudio();
              if (typeof onError === 'function') {
                onError('error', 'Failed reading microphone audio samples: ' + (sampleErr && sampleErr.message ? sampleErr.message : sampleErr));
              }
            }
          }, 100);

          resolve(JSON.stringify({ ok: true, code: 'started', message: '' }));
        })
        .catch(function (err) {
          try {
            if (ctx && ctx.state !== 'closed') ctx.close();
          } catch (_) {}
          var mapped = mapAudioError(err);
          queryPermissionState('microphone').then(function (permState) {
            var code = mapped.code;
            if (code === 'denied' && permState === 'denied') {
              code = 'blocked';
            }
            audioState.lastErrorCode = code;
            audioState.lastErrorMessage = mapped.message;
            resolve(JSON.stringify({ ok: false, code: code, message: mapped.message }));
          });
        });
    });
  }

  function requestAudioPermissionOnly() {
    return new Promise(function (resolve) {
      if (!isSecure()) {
        resolve(JSON.stringify({ ok: false, state: 'insecure', message: 'Microphone access requires HTTPS (or localhost).' }));
        return;
      }
      if (!hasMediaDevices()) {
        resolve(JSON.stringify({ ok: false, state: 'unavailable', message: 'MediaDevices.getUserMedia is not supported in this browser.' }));
        return;
      }
      acquireMicStream()
        .then(function (stream) {
          try {
            stream.getTracks().forEach(function (t) { t.stop(); });
          } catch (_) {}
          resolve(JSON.stringify({ ok: true, state: 'granted', message: '' }));
        })
        .catch(function (err) {
          var mapped = mapAudioError(err);
          queryPermissionState('microphone').then(function (permState) {
            var state = mapped.code;
            if (state === 'denied' && permState === 'denied') {
              state = 'blocked';
            }
            resolve(JSON.stringify({ ok: false, state: state, message: mapped.message }));
          });
        });
    });
  }

  function stopAudio() {
    audioState.generation++;
    cleanupAudio();
  }

  function getCurrentPositionJson(highAccuracy, timeoutMs) {
    return new Promise(function (resolve) {
      if (!isSecure()) {
        resolve(JSON.stringify({
          ok: false,
          code: 'insecure',
          message: 'Location access requires HTTPS (or localhost). Open HonkLess using an https:// URL.',
        }));
        return;
      }
      if (!hasGeolocation()) {
        resolve(JSON.stringify({
          ok: false,
          code: 'unavailable',
          message: 'Geolocation is not supported in this browser.',
        }));
        return;
      }
      var opts = {
        enableHighAccuracy: Boolean(highAccuracy),
        timeout: Number(timeoutMs) > 0 ? Number(timeoutMs) : 12000,
        maximumAge: 15000,
      };
      global.navigator.geolocation.getCurrentPosition(
        function (pos) {
          resolve(JSON.stringify({
            ok: true,
            latitude: pos.coords.latitude,
            longitude: pos.coords.longitude,
            accuracy: typeof pos.coords.accuracy === 'number' ? pos.coords.accuracy : null,
            timestamp: new Date(pos.timestamp || Date.now()).toISOString(),
          }));
        },
        function (err) {
          var codeNum = err && typeof err.code === 'number' ? err.code : 0;
          var rawMsg = err && err.message ? String(err.message) : '';
          if (codeNum === 1) {
            queryPermissionState('geolocation').then(function (permState) {
              var code = permState === 'denied' ? 'blocked' : 'denied';
              resolve(JSON.stringify({
                ok: false,
                code: code,
                message: 'Location permission was denied. Allow Location access in your browser site settings to display your current position on the map.',
              }));
            });
            return;
          }
          if (codeNum === 2) {
            resolve(JSON.stringify({
              ok: false,
              code: 'unavailable',
              message: rawMsg
                ? 'Location is currently unavailable: ' + rawMsg
                : 'Location position could not be determined. Check that device GPS/Location is turned on.',
            }));
            return;
          }
          if (codeNum === 3) {
            resolve(JSON.stringify({
              ok: false,
              code: 'timeout',
              message: 'Location request timed out. Move to an open area or check that GPS/Location services are enabled, then try again.',
            }));
            return;
          }
          resolve(JSON.stringify({
            ok: false,
            code: 'error',
            message: rawMsg || 'Could not retrieve current location.',
          }));
        },
        opts
      );
    });
  }

  function isValidApiKey(key) {
    if (!key || typeof key !== 'string') return false;
    var trimmed = key.trim();
    if (trimmed.length < 10) return false;
    if (trimmed.indexOf('YOUR_') === 0) return false;
    if (trimmed === 'REPLACE_ME') return false;
    return true;
  }

  function getConfiguredMapsApiKey() {
    var k = global.HONKLESS_GOOGLE_MAPS_API_KEY;
    return typeof k === 'string' ? k.trim() : '';
  }

  function loadGoogleMaps(apiKey, onAuthFailure) {
    var key = (typeof apiKey === 'string' ? apiKey.trim() : '') || getConfiguredMapsApiKey();
    if (typeof onAuthFailure === 'function') {
      mapsState.onAuthFailure = onAuthFailure;
    }

    if (mapsState.authFailed) {
      return Promise.resolve(JSON.stringify({
        ok: false,
        code: 'auth_failure',
        message: mapsState.authErrorMessage || 'Google Maps rejected the API key. Verify key restrictions, billing, and that Maps JavaScript API is enabled.',
      }));
    }

    if (global.google && global.google.maps && typeof global.google.maps.Map === 'function') {
      return Promise.resolve(JSON.stringify({ ok: true, code: 'loaded', message: '' }));
    }

    if (!isValidApiKey(key)) {
      return Promise.resolve(JSON.stringify({
        ok: false,
        code: 'missing_key',
        message: 'Google Maps API key is not configured yet. Showing interactive OpenStreetMap fallback with your live location and markers.',
      }));
    }

    if (mapsState.loadPromise && mapsState.loadedKey === key) {
      return mapsState.loadPromise;
    }

    mapsState.loadedKey = key;
    global.gm_authFailure = function () {
      mapsState.authFailed = true;
      mapsState.authErrorMessage =
        'Google Maps API key authentication failed. Check that Maps JavaScript API is enabled, billing is active, and HTTP referrer restrictions allow this origin.';
      if (typeof mapsState.onAuthFailure === 'function') {
        mapsState.onAuthFailure(mapsState.authErrorMessage);
      }
    };

    mapsState.loadPromise = new Promise(function (resolve) {
      var done = false;
      var timeoutId = global.setTimeout(function () {
        if (done) return;
        done = true;
        mapsState.loadPromise = null;
        resolve(JSON.stringify({
          ok: false,
          code: 'timeout',
          message: 'Timed out loading Google Maps JavaScript API. Check your internet connection or ad blocker.',
        }));
      }, 15000);

      global.__honklessGoogleMapsReady = function () {
        if (done) return;
        done = true;
        global.clearTimeout(timeoutId);
        if (mapsState.authFailed) {
          resolve(JSON.stringify({
            ok: false,
            code: 'auth_failure',
            message: mapsState.authErrorMessage,
          }));
          return;
        }
        resolve(JSON.stringify({ ok: true, code: 'loaded', message: '' }));
      };

      var script = global.document.createElement('script');
      script.async = true;
      script.defer = true;
      script.src =
        'https://maps.googleapis.com/maps/api/js?key=' +
        encodeURIComponent(key) +
        '&v=weekly&callback=__honklessGoogleMapsReady';
      script.onerror = function () {
        if (done) return;
        done = true;
        global.clearTimeout(timeoutId);
        mapsState.loadPromise = null;
        resolve(JSON.stringify({
          ok: false,
          code: 'network',
          message: 'Failed to load Google Maps JavaScript API script. Check your network connection or content blockers.',
        }));
      };
      global.document.head.appendChild(script);
    });

    return mapsState.loadPromise;
  }

  function escapeHtml(value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function updateGoogleMap(containerId, payloadJson, onMarkerSelect) {
    if (!global.google || !global.google.maps) return false;
    var el = global.document.getElementById(containerId);
    if (!el) return false;

    var payload;
    try {
      payload = JSON.parse(payloadJson);
    } catch (_) {
      return false;
    }

    var gm = global.google.maps;
    var entry = mapsState.instances[containerId];
    var center = {
      lat: Number(payload.centerLat) || 28.6139,
      lng: Number(payload.centerLng) || 77.2090,
    };
    var zoom = Number(payload.zoom) || 12;

    if (!entry || entry.container !== el) {
      var map = new gm.Map(el, {
        center: center,
        zoom: zoom,
        mapTypeControl: false,
        streetViewControl: false,
        fullscreenControl: true,
        zoomControl: true,
        gestureHandling: 'greedy',
      });
      entry = {
        container: el,
        map: map,
        markers: [],
        circles: [],
        userMarker: null,
        userCircle: null,
        infoWindow: new gm.InfoWindow(),
        lastBoundsKey: null,
      };
      mapsState.instances[containerId] = entry;
    }

    // Clear previous overlays.
    for (var i = 0; i < entry.markers.length; i++) {
      entry.markers[i].setMap(null);
    }
    entry.markers = [];
    for (var j = 0; j < entry.circles.length; j++) {
      entry.circles[j].setMap(null);
    }
    entry.circles = [];
    if (entry.userMarker) {
      entry.userMarker.setMap(null);
      entry.userMarker = null;
    }
    if (entry.userCircle) {
      entry.userCircle.setMap(null);
      entry.userCircle = null;
    }

    var bounds = new gm.LatLngBounds();
    var hasPoints = false;

    var circles = Array.isArray(payload.circles) ? payload.circles : [];
    for (var c = 0; c < circles.length; c++) {
      var ci = circles[c];
      var circle = new gm.Circle({
        map: entry.map,
        center: { lat: Number(ci.lat), lng: Number(ci.lng) },
        radius: Number(ci.radiusMeters) || 100,
        fillColor: ci.fillColor || '#2E7D32',
        fillOpacity: typeof ci.fillOpacity === 'number' ? ci.fillOpacity : 0.25,
        strokeColor: ci.strokeColor || ci.fillColor || '#2E7D32',
        strokeOpacity: 0.95,
        strokeWeight: Number(ci.strokeWidth) || 2,
        clickable: false,
      });
      entry.circles.push(circle);
    }

    var markers = Array.isArray(payload.markers) ? payload.markers : [];
    for (var m = 0; m < markers.length; m++) {
      (function (mi) {
        var pos = { lat: Number(mi.lat), lng: Number(mi.lng) };
        bounds.extend(pos);
        hasPoints = true;
        var marker = new gm.Marker({
          map: entry.map,
          position: pos,
          title: mi.title || '',
          label: mi.label
            ? {
                text: String(mi.label),
                color: mi.labelColor || '#FFFFFF',
                fontWeight: 'bold',
                fontSize: '12px',
              }
            : undefined,
          icon: {
            path: gm.SymbolPath.CIRCLE,
            scale: mi.selected ? 16 : 13,
            fillColor: mi.color || '#1565C0',
            fillOpacity: 1,
            strokeColor: '#FFFFFF',
            strokeWeight: mi.selected ? 3 : 2,
          },
          zIndex: mi.selected ? 20 : 10,
        });
        marker.addListener('click', function () {
          var html =
            '<div style="max-width:240px;font-family:sans-serif;color:#111;line-height:1.35;">' +
            '<strong style="display:block;margin-bottom:4px;">' + escapeHtml(mi.title) + '</strong>' +
            '<span style="font-size:12px;">' + escapeHtml(mi.snippet) + '</span>' +
            '</div>';
          entry.infoWindow.setContent(html);
          entry.infoWindow.open(entry.map, marker);
          if (typeof onMarkerSelect === 'function') {
            onMarkerSelect(String(mi.id));
          }
        });
        entry.markers.push(marker);
      })(markers[m]);
    }

    if (payload.userLocation && typeof payload.userLocation.lat === 'number') {
      var uPos = {
        lat: Number(payload.userLocation.lat),
        lng: Number(payload.userLocation.lng),
      };
      bounds.extend(uPos);
      hasPoints = true;
      if (typeof payload.userLocation.accuracyMeters === 'number' && payload.userLocation.accuracyMeters > 0) {
        entry.userCircle = new gm.Circle({
          map: entry.map,
          center: uPos,
          radius: Math.min(Number(payload.userLocation.accuracyMeters), 5000),
          fillColor: '#1A73E8',
          fillOpacity: 0.16,
          strokeColor: '#1A73E8',
          strokeOpacity: 0.55,
          strokeWeight: 1,
          clickable: false,
        });
      }
      entry.userMarker = new gm.Marker({
        map: entry.map,
        position: uPos,
        title: 'Your current location',
        icon: {
          path: gm.SymbolPath.CIRCLE,
          scale: 9,
          fillColor: '#1A73E8',
          fillOpacity: 1,
          strokeColor: '#FFFFFF',
          strokeWeight: 3,
        },
        zIndex: 100,
      });
      entry.userMarker.addListener('click', function () {
        var acc = typeof payload.userLocation.accuracyMeters === 'number'
          ? ' (±' + Math.round(payload.userLocation.accuracyMeters) + ' m)'
          : '';
        entry.infoWindow.setContent(
          '<div style="font-family:sans-serif;color:#111;font-size:12px;">' +
            '<strong>Your current location</strong><br/>' +
            uPos.lat.toFixed(5) + ', ' + uPos.lng.toFixed(5) + escapeHtml(acc) +
            '</div>'
        );
        entry.infoWindow.open(entry.map, entry.userMarker);
      });
    }

    var boundsKey = payload.boundsKey || '';
    if (boundsKey && boundsKey !== entry.lastBoundsKey) {
      entry.lastBoundsKey = boundsKey;
      if (payload.forcePanToUser && payload.userLocation) {
        entry.map.setCenter({
          lat: Number(payload.userLocation.lat),
          lng: Number(payload.userLocation.lng),
        });
        entry.map.setZoom(Math.max(zoom, 14));
      } else if (hasPoints && (markers.length + (payload.userLocation ? 1 : 0)) > 1) {
        entry.map.fitBounds(bounds, 48);
      } else {
        entry.map.setCenter(center);
        entry.map.setZoom(zoom);
      }
    }

    return true;
  }

  function destroyGoogleMap(containerId) {
    var entry = mapsState.instances[containerId];
    if (!entry) return;
    for (var i = 0; i < entry.markers.length; i++) {
      entry.markers[i].setMap(null);
    }
    for (var j = 0; j < entry.circles.length; j++) {
      entry.circles[j].setMap(null);
    }
    if (entry.userMarker) entry.userMarker.setMap(null);
    if (entry.userCircle) entry.userCircle.setMap(null);
    if (entry.infoWindow) entry.infoWindow.close();
    delete mapsState.instances[containerId];
  }

  global.HonkLessWeb = {
    isSecureContext: isSecure,
    hasMediaDevices: hasMediaDevices,
    hasGeolocation: hasGeolocation,
    queryPermissionState: queryPermissionState,
    audio: {
      start: startAudio,
      stop: stopAudio,
      requestPermissionOnly: requestAudioPermissionOnly,
      isActive: function () { return Boolean(audioState.active); },
      getLastError: function () {
        return JSON.stringify({
          code: audioState.lastErrorCode,
          message: audioState.lastErrorMessage,
        });
      },
    },
    location: {
      getCurrentPosition: getCurrentPositionJson,
    },
    maps: {
      getConfiguredApiKey: getConfiguredMapsApiKey,
      loadGoogleMaps: loadGoogleMaps,
      updateMap: updateGoogleMap,
      destroyMap: destroyGoogleMap,
    },
  };
})(window);
