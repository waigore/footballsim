class_name DebugHttp
extends RefCounted


const MAX_HEAD := 8192
const JSON_TYPE := "application/json"
const PNG_TYPE := "image/png"
const REASONS := {200: "OK", 400: "Bad Request", 404: "Not Found", 405: "Method Not Allowed",
	413: "Payload Too Large", 500: "Internal Server Error"}


static func head_end(buf: PackedByteArray) -> int:
	for i in range(maxi(0, buf.size() - 3)):
		if buf[i] == 13 and buf[i + 1] == 10 and buf[i + 2] == 13 and buf[i + 3] == 10:
			return i
	return -1


static func parse(head: String) -> Dictionary:
	var line := head.get_slice("\r\n", 0)
	var parts := line.split(" ", false)
	if parts.size() < 2:
		return {}
	var target := parts[1]
	var path := target.get_slice("?", 0).uri_decode()
	var query := {}
	if target.contains("?"):
		for pair in target.get_slice("?", 1).split("&", false):
			query[pair.get_slice("=", 0).uri_decode()] = pair.get_slice("=", 1).uri_decode() \
				if pair.contains("=") else ""
	return {"method": parts[0].to_upper(), "path": path, "query": query}


static func json(status: int, data: Variant) -> Dictionary:
	return {"status": status, "type": JSON_TYPE, "body": JSON.stringify(data).to_utf8_buffer()}


static func error(status: int, message: String) -> Dictionary:
	return json(status, {"error": message})


static func png(bytes: PackedByteArray) -> Dictionary:
	return {"status": 200, "type": PNG_TYPE, "body": bytes}


static func encode(response: Dictionary) -> PackedByteArray:
	var status := int(response.get("status", 500))
	var body: PackedByteArray = response.get("body", PackedByteArray())
	var head := "HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\n" % [
		status, REASONS.get(status, "OK"), str(response.get("type", JSON_TYPE)), body.size()]
	if status == 405:
		head += "Allow: GET\r\n"
	head += "Access-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
	var out := head.to_utf8_buffer()
	out.append_array(body)
	return out
