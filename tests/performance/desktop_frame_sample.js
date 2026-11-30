// Paste into the built-in developer console of the running HTTPS game or fixture.
async function captureIronFrontDesktopFrames(kind, seconds = 1800) {
    const manifests = {candidate: "release.json", stress: "qa-fixture.json"};
    if (kind !== "candidate" && kind !== "stress") {
        throw new Error('Choose "candidate" or "stress".');
    }
    if (!Number.isInteger(seconds) || seconds < 1 || seconds > 1800) {
        throw new Error("Sample duration must be 1–1800 seconds.");
    }
    if (location.protocol !== "https:") {
        throw new Error("Desktop release evidence must use the HTTPS export.");
    }
    const response = await fetch(new URL(manifests[kind], location.href), {cache: "no-store"});
    if (!response.ok) throw new Error(`Build metadata unavailable (HTTP ${response.status}).`);
    const build = await response.json();
    if (build.format !== 1 || !/^[a-f0-9]{40}$/.test(build.source_commit)
        || (kind === "stress" && build.fixture !== "dustline-200-unit-stress")
        || (kind === "candidate" && (!build.version || build.entrypoint !== "index.html"))) {
        throw new Error("Build metadata does not match the requested sample kind.");
    }

    const canvas = document.getElementById("canvas");
    const gl = canvas?.getContext("webgl2");
    if (!gl || gl.isContextLost()) throw new Error("Start the WebGL 2 match before sampling.");
    const rendererInfo = gl.getExtension("WEBGL_debug_renderer_info");
    const renderer = rendererInfo ? gl.getParameter(rendererInfo.UNMASKED_RENDERER_WEBGL) : null;
    const vendor = rendererInfo ? gl.getParameter(rendererInfo.UNMASKED_VENDOR_WEBGL) : null;
    const softwareHint = renderer
        ? /swiftshader|llvmpipe|softpipe|software|basic render|\bwarp\b/i.test(renderer)
        : null;
    const resolution = () => ({
        viewport_css: [innerWidth, innerHeight],
        canvas_css: [canvas.clientWidth, canvas.clientHeight],
        canvas_backing_pixels: [canvas.width, canvas.height],
        device_pixel_ratio: devicePixelRatio,
    });
    const initialResolution = resolution();
    const timestamp = new Date().toISOString();
    const samples = await new Promise((resolve, reject) => {
        const frames = [];
        let started, previous, animationFrame;
        const interrupted = () => {
            if (document.hidden) stop("The browser tab became hidden.");
        };
        const resized = () => stop("The viewport changed size during the sample.");
        const contextLost = () => stop("The WebGL context was lost.");
        function stop(reason) {
            cancelAnimationFrame(animationFrame);
            document.removeEventListener("visibilitychange", interrupted);
            window.removeEventListener("resize", resized);
            canvas.removeEventListener("webglcontextlost", contextLost);
            if (reason) reject(new Error(reason));
            else resolve(frames);
        }
        function frame(now) {
            started ??= now;
            if (previous !== undefined && now > previous) frames.push(now - previous);
            previous = now;
            if (now - started >= seconds * 1000) stop();
            else animationFrame = requestAnimationFrame(frame);
        }
        document.addEventListener("visibilitychange", interrupted);
        window.addEventListener("resize", resized);
        canvas.addEventListener("webglcontextlost", contextLost);
        if (document.hidden) stop("Make the browser tab visible before sampling.");
        else animationFrame = requestAnimationFrame(frame);
    });
    if (!samples.length || JSON.stringify(resolution()) !== JSON.stringify(initialResolution)) {
        throw new Error("A stable viewport and at least one frame interval are required.");
    }
    samples.sort((left, right) => left - right);
    const count = samples.length;
    const elapsed = samples.reduce((total, value) => total + value, 0);
    const percentile = (fraction) => samples[Math.ceil(count * fraction) - 1];
    const midpoint = Math.floor(count / 2);
    const median = count % 2 ? samples[midpoint] : (samples[midpoint - 1] + samples[midpoint]) / 2;
    const round = (value) => Number(value.toFixed(2));
    let browserVersions = null;
    try {
        const hints = await navigator.userAgentData?.getHighEntropyValues(["fullVersionList"]);
        browserVersions = hints?.fullVersionList ?? null;
    } catch {
        // Full browser build may need to be recorded from the browser's About page.
    }
    const evidence = {
        format: 1,
        kind,
        source_commit: build.source_commit,
        candidate_version: build.version ?? null,
        fixture: build.fixture ?? null,
        started_at: timestamp,
        user_agent: navigator.userAgent,
        browser_versions: browserVersions,
        resolution: initialResolution,
        webgl_renderer: renderer,
        webgl_vendor: vendor,
        software_renderer_hint: softwareHint,
        requested_seconds: seconds,
        measured_seconds: round(elapsed / 1000),
        frame_intervals: count,
        average_browser_fps: round(count * 1000 / elapsed),
        median_frame_ms: round(median),
        p95_frame_ms: round(percentile(0.95)),
        p99_frame_ms: round(percentile(0.99)),
    };
    console.log(JSON.stringify(evidence, null, 2));
    return evidence;
}
