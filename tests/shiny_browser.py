"""Check real Shiny input serialization and the R result in a headless browser."""
import os
import socket
import subprocess
import time
from playwright.sync_api import sync_playwright, expect

with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]

run = ('shiny::runApp("retirement_calculator.R", host="127.0.0.1", '
       f'port={port}, launch.browser=FALSE)')
server = subprocess.Popen([os.getenv("RSCRIPT", "Rscript"), "-e", run])
try:
    for _ in range(150):
        if server.poll() is not None:
            raise RuntimeError("Shiny exited before startup")
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=.3):
                break
        except OSError:
            time.sleep(.1)
    else:
        raise TimeoutError("Shiny failed to start")
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=os.getenv("CHROMIUM_PATH"))
        page = browser.new_page()
        page.goto(f"http://127.0.0.1:{port}")
        result = page.locator("#result_box")
        expect(result).to_contain_text("Enter your assumptions", timeout=10000)
        page.click("#run_sim")
        expect(result).to_contain_text("95.46%")
        page.fill("#death_age", "41")
        page.press("#death_age", "Enter")
        expect(result).to_contain_text("deterministic")
        expect(result).to_contain_text("$66,000")
        page.fill("#monthly_target", "")
        expect(result).to_contain_text("Assumptions changed")
        page.click("#run_sim")
        expect(result).to_contain_text("Monthly spending")
        page.fill("#monthly_target", "5000")
        page.fill("#death_age", "90")
        page.click("#run_sim")
        expect(result).to_contain_text("Independent check")
        page.fill("#voo_price", "1000")
        expect(result).to_contain_text("2,295.00 VOO")
        for _ in range(3):
            old = page.input_value("#seed")
            page.click("#redraw")
            expect(page.locator("#seed")).not_to_have_value(old)
            seed = page.input_value("#seed")
            expect(result).to_contain_text("seed " + seed)
            expect(result).to_contain_text("Independent check")
            # Force a subsequent server round trip after the numeric seed update.
            page.fill("#voo_price", "999.99")
            expect(result).to_contain_text("$999.99")
            page.fill("#voo_price", "1000")
            expect(result).to_contain_text("$1,000.00 each")
        browser.close()
        print("Shiny browser tests passed.")
finally:
    server.terminate()
    try:
        server.wait(timeout=5)
    except subprocess.TimeoutExpired:
        server.kill()
        server.wait()
