"""Smoke-test the unmodified page over file://. No server is needed."""
import os
from pathlib import Path

from playwright.sync_api import sync_playwright, expect

URL = (Path(__file__).resolve().parents[1] / "index.html").as_uri()

with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=os.getenv("CHROMIUM_PATH"))
    errors, requests = [], []

    def app(width, mobile=False):
        page = browser.new_page(viewport={"width": width, "height": 820},
                                color_scheme="dark", reduced_motion="reduce",
                                is_mobile=mobile, has_touch=mobile)
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("request", lambda req: requests.append(req.url)
                if req.url.startswith(("http:", "https:")) else None)
        page.goto(URL)
        expect(page.locator("input:invalid")).to_have_count(0)
        return page

    page = app(1366)
    result = page.locator("#result")
    amount = page.locator(".principal")
    run = page.locator("#run")
    horizon = page.locator("#horizon")
    settings = page.locator("#advanced > summary")
    expect(page.locator("#nom_return")).to_be_hidden()
    expect(settings).to_contain_text("Return 10.33%")
    expect(horizon).to_have_text("50 annual withdrawals · ages 40–89")
    page.fill("#retire_age", "55")
    page.fill("#death_age", "80")
    expect(horizon).to_have_text("25 annual withdrawals · ages 55–79")
    page.fill("#death_age", "55")
    expect(horizon).to_contain_text("higher")
    page.fill("#death_age", "54")
    expect(horizon).to_contain_text("higher")
    page.fill("#death_age", "")
    expect(horizon).to_have_text("Enter two valid ages.")
    page.fill("#death_age", "56")
    expect(horizon).to_have_text("1 annual withdrawal · age 55")
    page.fill("#retire_age", "40")
    page.fill("#death_age", "90")
    # Instrument the call boundary only. Keep the calculator and random stream intact.
    page.evaluate("""() => {
      const calculate = requiredPrincipal;
      window.calls = 0;
      requiredPrincipal = (...args) => { window.calls++; return calculate(...args); };
    }""")
    expect(page.locator("#budget")).to_contain_text("$66,000.00")
    run.click()
    expect(amount).to_have_text("$2,318,000")
    expect(result).to_contain_text("95.0%")
    expect(result).to_contain_text("$2,265,000 – $2,364,000")
    for removed in ("fitting paths", "new paths", "Wilson", "95.38%", "95.01%", "fell below"):
        expect(result).not_to_contain_text(removed)
    expect(result).to_contain_text("50 annual withdrawals")
    expect(page.locator(".principal-sub")).to_have_text(horizon.inner_text())
    settings.click()
    page.fill("#voo_price", "1000")
    expect(page.locator("#quote")).to_contain_text("2,318.00 VOO")
    run.click()
    expect(run).to_be_enabled()
    assert page.evaluate("window.calls") == 1
    page.fill("#voo_price", "0.001")
    expect(amount).to_have_count(0)
    page.fill("#voo_price", "663")
    expect(amount).to_have_text("$2,318,000")
    assert page.evaluate("window.calls") == 1
    page.fill("#monthly_target", "4500")
    expect(amount).to_have_count(0)
    expect(result).to_contain_text("changed")
    expect(page.locator("#budget")).to_contain_text("$60,000.00")

    for selector, value in [("monthly_target",""), ("annual_health_prem",""), ("seed",""),
                            ("nom_return","0.1033"), ("nom_return","1033"), ("return_sd",""),
                            ("death_age","40.5"), ("death_age","40"), ("retire_age","18"),
                            ("voo_price","0"), ("tax_rate_value","60.5"), ("target_value","95.1")]:
        field = page.locator("#" + selector)
        before = field.input_value()
        field.fill(value)
        field.press("Enter")
        expect(page.locator("input:invalid").first).to_be_visible()
        run.click()
        expect(amount).to_have_count(0)
        assert page.evaluate("window.calls") == 1
        field.fill(before)
        expect(page.locator("input:invalid")).to_have_count(0)

    # A collapsed invalid control must be revealed and focusable on submit.
    page.fill("#nom_return", "")
    settings.click()
    expect(page.locator("#nom_return")).to_be_hidden()
    run.click()
    expect(page.locator("#nom_return")).to_be_visible()
    expect(page.locator("#nom_return")).to_be_focused()
    page.fill("#nom_return", "7")
    settings.click()
    expect(settings).to_contain_text("Return 7.00%")
    settings.click()
    page.fill("#nom_return", "10.33")
    page.fill("#monthly_target", "5000")
    page.fill("#death_age", "41")
    page.press("#death_age", "Enter")
    expect(amount).to_have_text("$66,000")
    expect(page.locator(".principal-sub")).to_have_text("1 annual withdrawal · age 40")
    expect(result).to_contain_text("deterministic")
    expect(result).not_to_contain_text("Wilson")
    page.fill("#tax_rate_value", "20")
    expect(page.locator("#tax_rate")).to_have_value("20")
    expect(page.locator("#tax_rate")).to_have_attribute("aria-valuetext", "20%")
    page.press("#target", "ArrowRight")
    expect(page.locator("#target_value")).to_have_value("95.5")
    run.click()
    expect(amount).to_have_text("$83,000")
    page.fill("#monthly_target", "0")
    page.fill("#annual_health_prem", "0")
    run.click()
    expect(amount).to_have_text("$0")
    page.fill("#death_age", "90")
    page.fill("#tax_rate_value", "0")
    page.fill("#target_value", "95")
    page.fill("#monthly_target", "5000")
    page.fill("#annual_health_prem", "6000")
    page.fill("#seed", "0")
    run.click()
    expect(result).to_contain_text("fell below")
    expect(result).not_to_contain_text("94.77%")
    expect(result).not_to_contain_text("Wilson")
    expect(amount).to_have_text("$2,251,000")
    page.locator("#redraw").click()
    expect(run).to_be_enabled()
    expect(page.locator("#seed")).not_to_have_value("0")
    expect(result).to_contain_text("seed " + page.locator("#seed").input_value())
    assert "NaN" not in result.inner_text()
    page.close()

    phone = app(360, True)
    phone.fill("#retire_age", "50")
    expect(phone.locator("#horizon")).to_have_text("40 annual withdrawals · ages 50–89")
    phone.tap("#target_value")
    phone.fill("#target_value", "90")
    expect(phone.locator("#target")).to_have_value("90")
    phone.tap("#run")
    expect(phone.locator("#quote")).to_be_visible()
    expect(phone.locator(".principal-sub")).to_have_text("40 annual withdrawals · ages 50–89")
    for expanded in (False, True):
        if expanded:
            phone.tap("#advanced > summary")
            expect(phone.locator("#seed")).to_be_visible()
        for width in (320, 360, 390, 540, 541, 768, 880, 881, 1024, 1366):
            phone.set_viewport_size({"width": width, "height": 820})
            assert phone.evaluate("document.documentElement.scrollWidth <= innerWidth"), width
    assert not errors, errors
    assert not requests, requests
    print("Chromium", browser.version, "passed desktop, mobile layout, validation and replay checks.")
    browser.close()
