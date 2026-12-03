package com.hayuya.browser;
import java.io.*;
public final class GlbValidator {
    public static final long MAX_BYTES = 512L * 1024 * 1024;
    private static long u32(DataInputStream in) throws IOException { return Integer.toUnsignedLong(Integer.reverseBytes(in.readInt())); }
    // Structural GLB v2 validation only; does not validate the glTF JSON schema or mesh semantics.
    public static long validate(InputStream stream) throws IOException {
        DataInputStream in = new DataInputStream(stream);
        if (u32(in) != 0x46546c67L || u32(in) != 2) throw new IOException("Not GLB v2");
        long total = u32(in);
        if (total < 24 || total > MAX_BYTES || total % 4 != 0) throw new IOException("Invalid length");
        long remaining = total - 12; int chunks = 0; boolean bin = false;
        while (remaining > 0) {
            if (remaining < 8) throw new IOException("Incomplete chunk header");
            long size = u32(in), type = u32(in); remaining -= 8;
            if (size % 4 != 0 || size > remaining) throw new IOException("Invalid chunk size");
            if (chunks == 0 && (type != 0x4e4f534aL || size == 0)) throw new IOException("Missing JSON chunk");
            if (chunks > 0 && type == 0x4e4f534aL) throw new IOException("Duplicate JSON chunk");
            if (type == 0x004e4942L) { if (bin || chunks != 1) throw new IOException("Invalid BIN chunk"); bin = true; }
            byte[] buf = new byte[8192]; long left = size;
            while (left > 0) { int count = in.read(buf, 0, (int)Math.min(left, buf.length)); if (count < 0) throw new EOFException(); left -= count; }
            remaining -= size; chunks++;
        }
        if (in.read() != -1) throw new IOException("Trailing bytes");
        return total;
    }
}
