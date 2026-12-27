const http = require("http");
const fs = require("fs");
const path = require("path");

const root = path.resolve(process.cwd());
const contentTypes = {
	".html": "text/html; charset=utf-8",
	".js": "text/javascript; charset=utf-8",
	".wasm": "application/wasm",
	".pck": "application/octet-stream",
	".png": "image/png",
	".ico": "image/x-icon",
};

http.createServer((request, response) => {
	let pathname;
	try {
		pathname = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
	} catch {
		response.writeHead(400).end("Bad request");
		return;
	}

	const filePath = path.resolve(root, `.${pathname}`);
	if (filePath !== root && !filePath.startsWith(`${root}${path.sep}`)) {
		response.writeHead(403).end("Forbidden");
		return;
	}

	fs.readFile(filePath, (error, content) => {
		if (error) {
			response.writeHead(404).end("Not found");
			return;
		}

		response.writeHead(200, {
			"Content-Type": contentTypes[path.extname(filePath)] || "application/octet-stream",
			"Cache-Control": "no-store",
		});
		response.end(content);
	});
}).listen(8001, "127.0.0.1", () => {
	console.log("Fieldwork preview is ready at http://127.0.0.1:8001/index.html");
	console.log("Leave this window open while you play. Press Ctrl+C to stop the preview.");
});
