// ================= TIỆN ÍCH LƯU TRỮ, TOAST, CLIPBOARD =================
const DEFAULT_DISCOUNT_RATES = [20, 25, 30, 33, 40, 50];
const AUTO_RESET_OPTIONS = [1000, 1500, 2000, 0];

function loadStorage(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (raw === null) return fallback;
    return JSON.parse(raw);
  } catch (e) {
    return fallback;
  }
}

function saveStorage(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch (e) {}
}

let toastTimer = null;
const toastEl = document.getElementById('toast');
function showToast(message, duration = 2000) {
  if (!toastEl) return;
  toastEl.textContent = message;
  toastEl.classList.remove('hidden');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    toastEl.classList.add('hidden');
  }, duration);
}

async function copyToClipboard(text) {
  if (!text) return false;
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch (e) {}

  // Fallback cho trình duyệt cũ hoặc môi trường không HTTPS
  try {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand('copy');
    document.body.removeChild(ta);
    return ok;
  } catch (e) {
    return false;
  }
}

// ================= TRẠNG THÁI CÀI ĐẶT TOÀN APP =================
let soundEnabled = loadStorage('bhx_sound', true);
let darkMode = loadStorage('bhx_dark_mode', false);
let autoResetMs = loadStorage('bhx_auto_reset_ms', 1000);
if (!AUTO_RESET_OPTIONS.includes(autoResetMs)) autoResetMs = 1000;
let qrAutoCopy = loadStorage('bhx_qr_auto_copy', false);
let isScrollLocked = false;

// ================= HỆ THỐNG ÂM THANH & RUNG =================
let audioCtx = null;
function playBeep(freq = 1200, duration = 0.09) {
  if (!soundEnabled) return;
  try {
    if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    if (audioCtx.state === 'suspended') audioCtx.resume();
    const oscillator = audioCtx.createOscillator();
    const gainNode = audioCtx.createGain();
    oscillator.type = 'sine';
    oscillator.frequency.setValueAtTime(freq, audioCtx.currentTime);
    gainNode.gain.setValueAtTime(0.09, audioCtx.currentTime);
    gainNode.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + duration);
    oscillator.connect(gainNode);
    gainNode.connect(audioCtx.destination);
    oscillator.start();
    oscillator.stop(audioCtx.currentTime + duration);
  } catch (e) {}
}

function vibrateDevice(pattern = 12) {
  if (!soundEnabled) return;
  try {
    if ('vibrate' in navigator) navigator.vibrate(pattern);
  } catch (e) {}
}

// ================= HỆ THỐNG CHUYỂN TAB VÀ MENU =================
const tabBtns = document.querySelectorAll('.tab-btn');
const tabContents = document.querySelectorAll('.tab-content');
let activeTabId = 'tab-gia';

const fabMenuContainer = document.getElementById('fab-menu-container');
const mainFabBtn = document.getElementById('main-fab-btn');
const fabDropdown = document.getElementById('fab-dropdown');
const menuAddDiscount = document.getElementById('menu-add-discount');
const menuToggleScroll = document.getElementById('menu-toggle-scroll');
const menuAutoReset = document.getElementById('menu-auto-reset');
const menuToggleSound = document.getElementById('menu-toggle-sound');
const menuToggleTheme = document.getElementById('menu-toggle-theme');
const menuWakeLock = document.getElementById('menu-wake-lock');

function applyTheme() {
  document.body.classList.toggle('dark-mode', darkMode);
  const metaTheme = document.querySelector('meta[name="theme-color"]');
  if (metaTheme) metaTheme.setAttribute('content', darkMode ? '#111317' : '#008b4b');
  if (menuToggleTheme) {
    menuToggleTheme.textContent = darkMode ? '☀️ Chế độ tối: BẬT' : '🌙 Chế độ tối: TẮT';
  }
}

function updateMenuLabels() {
  if (menuToggleSound) {
    menuToggleSound.textContent = soundEnabled
      ? '🔊 Âm thanh & Rung: BẬT'
      : '🔇 Âm thanh & Rung: TẮT';
  }
  if (menuAutoReset) {
    const label = autoResetMs === 0 ? 'TẮT' : `${(autoResetMs / 1000).toFixed(1)}s`;
    menuAutoReset.textContent = `⏱️ Tự xóa số: ${label}`;
  }
  if (menuToggleScroll) {
    menuToggleScroll.style.display = activeTabId === 'tab-gia' ? 'block' : 'none';
  }
  if (menuAddDiscount) {
    menuAddDiscount.style.display = activeTabId === 'tab-gia' ? 'block' : 'none';
  }
  if (menuAutoReset) {
    menuAutoReset.style.display = activeTabId === 'tab-gia' ? 'block' : 'none';
  }
}

// 1. Logic chuyển tab
tabBtns.forEach((btn) => {
  btn.onclick = () => {
    const targetId = btn.getAttribute('data-target');
    if (targetId === activeTabId) return;

    tabBtns.forEach((b) => b.classList.remove('active'));
    tabContents.forEach((c) => c.classList.remove('active'));
    btn.classList.add('active');
    document.getElementById(targetId).classList.add('active');
    activeTabId = targetId;

    if (targetId !== 'tab-gia' && isScrollLocked) {
      setScrollLock(false);
    }
    updateMenuLabels();

    if (targetId === 'tab-qr') {
      if (typeof startScan === 'function') startScan();
    } else {
      if (typeof stopScan === 'function') stopScan();
    }
  };
});

// 2. Logic Bật/Tắt Dropdown Menu
if (mainFabBtn) {
  mainFabBtn.onclick = (e) => {
    e.stopPropagation();
    fabDropdown.classList.toggle('hidden');
  };
  document.addEventListener('click', (e) => {
    if (fabMenuContainer && !fabMenuContainer.contains(e.target)) {
      fabDropdown.classList.add('hidden');
    }
  });
}

function setScrollLock(locked) {
  isScrollLocked = locked;
  document.body.classList.toggle('no-scroll', isScrollLocked);
  if (menuToggleScroll) {
    menuToggleScroll.innerHTML = isScrollLocked
      ? '🔒 Khóa cuộn trang: <span style="color:var(--bhx-orange)">ĐANG BẬT</span>'
      : '🔓 Khóa cuộn trang: TẮT';
  }
}

if (menuToggleScroll) {
  menuToggleScroll.onclick = () => {
    setScrollLock(!isScrollLocked);
    fabDropdown.classList.add('hidden');
    showToast(isScrollLocked ? 'Đã khóa cuộn màn hình' : 'Đã mở khóa cuộn');
  };
}

if (menuAutoReset) {
  menuAutoReset.onclick = () => {
    const idx = AUTO_RESET_OPTIONS.indexOf(autoResetMs);
    autoResetMs = AUTO_RESET_OPTIONS[(idx + 1) % AUTO_RESET_OPTIONS.length];
    saveStorage('bhx_auto_reset_ms', autoResetMs);
    updateMenuLabels();
    const label = autoResetMs === 0 ? 'Tắt' : `${(autoResetMs / 1000).toFixed(1)} giây`;
    showToast(`Tự xóa số sau: ${label}`);
  };
}

if (menuToggleSound) {
  menuToggleSound.onclick = () => {
    soundEnabled = !soundEnabled;
    saveStorage('bhx_sound', soundEnabled);
    updateMenuLabels();
    if (soundEnabled) {
      playBeep(1200, 0.08);
      vibrateDevice(15);
    }
    showToast(soundEnabled ? 'Đã bật âm thanh & rung' : 'Đã tắt âm thanh & rung');
  };
}

if (menuToggleTheme) {
  menuToggleTheme.onclick = () => {
    darkMode = !darkMode;
    saveStorage('bhx_dark_mode', darkMode);
    applyTheme();
    fabDropdown.classList.add('hidden');
  };
}

// ================= LOGIC TAB 1: TÍNH GIÁ TEM =================
let discountRates = loadStorage('bhx_discount_rates', [...DEFAULT_DISCOUNT_RATES]);
if (!Array.isArray(discountRates) || discountRates.length === 0) {
  discountRates = [...DEFAULT_DISCOUNT_RATES];
}
let priceHistory = loadStorage('bhx_price_history', []);
if (!Array.isArray(priceHistory)) priceHistory = [];

let currentInput = '0';
let selectedDiscount = null;
let shouldResetInput = false;
let lastKeyTime = 0;

const giaGhiTemEl = document.getElementById('gia-ghi-tem');
const giaGocEl = document.getElementById('gia-goc');
const chuaLamTronEl = document.getElementById('chua-lam-tron');
const activeDiscountBadge = document.getElementById('active-discount-badge');
const buttonContainer = document.getElementById('button-container');
const priceHistoryStrip = document.getElementById('price-history-strip');
const priceHistoryItemsEl = document.getElementById('price-history-items');
const btnClearPriceHistory = document.getElementById('btn-clear-price-history');

function formatNumber(num) {
  if (!num || num === 0) return '0';
  return new Intl.NumberFormat('vi-VN').format(num);
}

function customRounding(num) {
  const remainder = num % 1000;
  const base = num - remainder;
  if (remainder <= 200) return base;
  if (remainder <= 500) return base + 500;
  return base + 1000;
}

function computeCurrentPrice() {
  const typedNumber = parseInt(currentInput, 10) || 0;
  const originalPrice = typedNumber * 100;
  if (selectedDiscount !== null && originalPrice > 0) {
    // Phép nhân số nguyên tuyệt đối chính xác, tránh lỗi dấu phẩy động
    const discountedPrice = typedNumber * (100 - selectedDiscount);
    const finalPrice = customRounding(discountedPrice);
    return { typedNumber, originalPrice, discountedPrice, finalPrice };
  }
  return {
    typedNumber,
    originalPrice,
    discountedPrice: 0,
    finalPrice: originalPrice
  };
}

function saveCurrentToPriceHistory() {
  const { originalPrice, finalPrice } = computeCurrentPrice();
  if (originalPrice <= 0) return;

  const top = priceHistory[0];
  if (
    top &&
    top.input === currentInput &&
    top.discount === selectedDiscount &&
    top.finalPrice === finalPrice
  ) {
    return;
  }

  priceHistory.unshift({
    input: currentInput,
    discount: selectedDiscount,
    originalPrice,
    finalPrice
  });
  if (priceHistory.length > 8) priceHistory.pop();
  saveStorage('bhx_price_history', priceHistory);
  renderPriceHistory();
}

function renderPriceHistory() {
  if (!priceHistoryStrip || !priceHistoryItemsEl) return;
  if (priceHistory.length === 0) {
    priceHistoryStrip.classList.add('hidden');
    return;
  }
  priceHistoryStrip.classList.remove('hidden');
  priceHistoryItemsEl.innerHTML = '';

  priceHistory.forEach((entry) => {
    const chip = document.createElement('button');
    chip.type = 'button';
    chip.className = 'price-hist-chip';

    const origText = formatNumber(entry.originalPrice);
    const discText = entry.discount !== null ? ` -${entry.discount}%` : '';
    const prefix = document.createTextNode(`${origText}${discText} → `);
    const strong = document.createElement('strong');
    strong.textContent = formatNumber(entry.finalPrice);

    chip.appendChild(prefix);
    chip.appendChild(strong);
    chip.onclick = () => {
      vibrateDevice(10);
      currentInput = entry.input;
      selectedDiscount = entry.discount;
      shouldResetInput = true;
      lastKeyTime = Date.now();
      initDiscountButtons();
      updateDisplay();
    };
    priceHistoryItemsEl.appendChild(chip);
  });
}

if (btnClearPriceHistory) {
  btnClearPriceHistory.onclick = () => {
    priceHistory = [];
    saveStorage('bhx_price_history', priceHistory);
    renderPriceHistory();
  };
}

function initDiscountButtons() {
  buttonContainer.innerHTML = '';
  discountRates.forEach((rate) => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'discount-btn';
    if (rate === selectedDiscount) btn.classList.add('active');
    btn.textContent = `${rate}%`;
    btn.onclick = () => {
      vibrateDevice(10);
      document.querySelectorAll('.discount-btn').forEach((b) => b.classList.remove('active'));
      if (selectedDiscount === rate) {
        selectedDiscount = null;
        shouldResetInput = false;
      } else {
        btn.classList.add('active');
        selectedDiscount = rate;
        shouldResetInput = true;
      }
      lastKeyTime = Date.now();
      updateDisplay();
    };
    buttonContainer.appendChild(btn);
  });
}

function updateDisplay() {
  const { originalPrice, discountedPrice, finalPrice } = computeCurrentPrice();
  giaGocEl.textContent = formatNumber(originalPrice) + ' đ';

  const formattedFinal = formatNumber(finalPrice);
  giaGhiTemEl.textContent = formattedFinal;

  // Tự động co cỡ chữ khi số tiền lớn
  giaGhiTemEl.classList.remove('size-md', 'size-sm');
  if (formattedFinal.length >= 11) {
    giaGhiTemEl.classList.add('size-sm');
  } else if (formattedFinal.length >= 8) {
    giaGhiTemEl.classList.add('size-md');
  }

  if (selectedDiscount !== null && originalPrice > 0) {
    chuaLamTronEl.textContent = formatNumber(discountedPrice) + ' đ';
    if (activeDiscountBadge) {
      const saved = originalPrice - finalPrice;
      activeDiscountBadge.textContent =
        saved > 0
          ? `-${selectedDiscount}% · Giảm ${formatNumber(saved)} đ`
          : `-${selectedDiscount}%`;
      activeDiscountBadge.classList.remove('hidden');
    }
  } else {
    chuaLamTronEl.textContent = '0 đ';
    if (activeDiscountBadge) {
      if (selectedDiscount !== null) {
        activeDiscountBadge.textContent = `Đang chọn -${selectedDiscount}%`;
        activeDiscountBadge.classList.remove('hidden');
      } else {
        activeDiscountBadge.classList.add('hidden');
      }
    }
  }
}

function handleKeypadInput(val) {
  const now = Date.now();
  const isTimeout = autoResetMs > 0 && now - lastKeyTime > autoResetMs && currentInput !== '0';
  lastKeyTime = now;

  if (val === 'C') {
    saveCurrentToPriceHistory();
    vibrateDevice(14);
    currentInput = '0';
    shouldResetInput = false;
    updateDisplay();
    return;
  }

  if (val === 'BACK') {
    vibrateDevice(10);
    if (shouldResetInput || isTimeout) {
      saveCurrentToPriceHistory();
      currentInput = '0';
      shouldResetInput = false;
    } else {
      currentInput = currentInput.slice(0, -1);
      if (currentInput === '') currentInput = '0';
    }
    updateDisplay();
    return;
  }

  if (shouldResetInput || isTimeout) {
    saveCurrentToPriceHistory();
    playBeep(1200, 0.08);
    vibrateDevice(15);
    currentInput = val;
    shouldResetInput = false;
  } else {
    vibrateDevice(10);
    if (currentInput === '0') currentInput = val;
    else if (currentInput.length < 9) currentInput += val;
  }
  updateDisplay();
}

document.querySelectorAll('.key').forEach((key) => {
  key.addEventListener('touchstart', () => key.classList.add('pressed'), { passive: true });
  key.addEventListener('touchend', () => key.classList.remove('pressed'), { passive: true });
  key.addEventListener('touchcancel', () => key.classList.remove('pressed'), { passive: true });
  key.addEventListener('mousedown', () => key.classList.add('pressed'));
  key.addEventListener('mouseup', () => key.classList.remove('pressed'));
  key.addEventListener('mouseleave', () => key.classList.remove('pressed'));

  key.onclick = () => {
    const val = key.getAttribute('data-key');
    handleKeypadInput(val);
  };
});

// Chạm vào giá ghi tem để copy nhanh
if (giaGhiTemEl) {
  giaGhiTemEl.onclick = async () => {
    const { finalPrice } = computeCurrentPrice();
    if (finalPrice <= 0) return;
    const text = formatNumber(finalPrice);
    if (await copyToClipboard(text)) {
      playBeep(1400, 0.07);
      vibrateDevice(15);
      showToast(`Đã copy giá: ${text} đ`);
    }
  };
}

// Hỗ trợ bàn phím vật lý trên máy tính / máy tính bảng
document.addEventListener('keydown', (e) => {
  if (activeTabId !== 'tab-gia') return;
  if (settingsModal && !settingsModal.classList.contains('hidden')) return;
  const tag = document.activeElement?.tagName;
  if (tag === 'INPUT' || tag === 'TEXTAREA') return;

  if (e.key >= '0' && e.key <= '9') {
    e.preventDefault();
    handleKeypadInput(e.key);
  } else if (e.key === 'Backspace') {
    e.preventDefault();
    handleKeypadInput('BACK');
  } else if (e.key === 'Escape' || e.key === 'Delete' || e.key.toLowerCase() === 'c') {
    e.preventDefault();
    handleKeypadInput('C');
  }
});

// ================= MODAL QUẢN LÝ MỨC GIẢM =================
const settingsModal = document.getElementById('settings-modal');
const btnCancelModal = document.getElementById('btn-cancel-modal');
const btnAddModal = document.getElementById('btn-add-modal');
const btnResetDiscounts = document.getElementById('btn-reset-discounts');
const newDiscountInput = document.getElementById('new-discount-input');
const modalDiscountList = document.getElementById('modal-discount-list');

function renderModalDiscountList() {
  if (!modalDiscountList) return;
  modalDiscountList.innerHTML = '';
  discountRates.forEach((rate) => {
    const chip = document.createElement('span');
    chip.className = 'modal-rate-chip';
    chip.appendChild(document.createTextNode(`${rate}%`));

    const del = document.createElement('button');
    del.type = 'button';
    del.className = 'modal-rate-del';
    del.textContent = '×';
    del.title = `Xóa mức ${rate}%`;
    del.onclick = () => {
      if (discountRates.length <= 1) {
        showToast('Cần giữ lại ít nhất 1 mức giảm!');
        return;
      }
      discountRates = discountRates.filter((r) => r !== rate);
      if (selectedDiscount === rate) {
        selectedDiscount = null;
        updateDisplay();
      }
      saveStorage('bhx_discount_rates', discountRates);
      initDiscountButtons();
      renderModalDiscountList();
      showToast(`Đã xóa mức ${rate}%`);
    };

    chip.appendChild(del);
    modalDiscountList.appendChild(chip);
  });
}

function addNewDiscountRate() {
  const newRate = parseInt(newDiscountInput.value, 10);
  if (isNaN(newRate) || newRate <= 0 || newRate > 99) {
    showToast('Vui lòng nhập số % từ 1 đến 99!');
    return;
  }
  if (discountRates.includes(newRate)) {
    showToast(`Mức ${newRate}% đã tồn tại!`);
    return;
  }
  discountRates.push(newRate);
  discountRates.sort((a, b) => a - b);
  saveStorage('bhx_discount_rates', discountRates);
  initDiscountButtons();
  renderModalDiscountList();
  newDiscountInput.value = '';
  showToast(`Đã thêm mức giảm ${newRate}%`);
}

if (menuAddDiscount) {
  menuAddDiscount.onclick = () => {
    fabDropdown.classList.add('hidden');
    renderModalDiscountList();
    settingsModal.classList.remove('hidden');
    newDiscountInput.value = '';
    newDiscountInput.focus();
  };
}

if (btnCancelModal) {
  btnCancelModal.onclick = () => settingsModal.classList.add('hidden');
}
if (settingsModal) {
  settingsModal.onclick = (e) => {
    if (e.target === settingsModal) settingsModal.classList.add('hidden');
  };
}
if (btnAddModal) btnAddModal.onclick = addNewDiscountRate;
if (newDiscountInput) {
  newDiscountInput.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') addNewDiscountRate();
  });
}
if (btnResetDiscounts) {
  btnResetDiscounts.onclick = () => {
    discountRates = [...DEFAULT_DISCOUNT_RATES];
    if (selectedDiscount !== null && !discountRates.includes(selectedDiscount)) {
      selectedDiscount = null;
      updateDisplay();
    }
    saveStorage('bhx_discount_rates', discountRates);
    initDiscountButtons();
    renderModalDiscountList();
    showToast('Đã khôi phục mức giảm mặc định');
  };
}

// ================= LOGIC TAB 2: TÍNH NGÀY HSD & KIỂM TRA CẬN DATE =================
const WEEKDAYS_VI = ['Chủ Nhật', 'Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'];

function parseLocalDate(dateStr) {
  if (!dateStr) return null;
  const parts = dateStr.split('-').map(Number);
  if (parts.length !== 3 || parts.some(isNaN)) return null;
  return new Date(parts[0], parts[1] - 1, parts[2]);
}

function toInputDateString(date) {
  const yyyy = date.getFullYear();
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  const dd = String(date.getDate()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd}`;
}

function formatDateObj(date) {
  const dd = String(date.getDate()).padStart(2, '0');
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  const yyyy = date.getFullYear();
  return `${dd}/${mm}/${yyyy}`;
}

function getTodayLocal() {
  const now = new Date();
  return new Date(now.getFullYear(), now.getMonth(), now.getDate());
}

function diffCalendarDays(fromDate, toDate) {
  const utcFrom = Date.UTC(fromDate.getFullYear(), fromDate.getMonth(), fromDate.getDate());
  const utcTo = Date.UTC(toDate.getFullYear(), toDate.getMonth(), toDate.getDate());
  return Math.round((utcTo - utcFrom) / 86400000);
}

function addDays30DayCalendar(dateObj, daysToAdd) {
  let y = dateObj.getFullYear();
  let m = dateObj.getMonth();
  let d = dateObj.getDate();
  if (d > 30) d = 30;
  let totalDays = d + daysToAdd;
  while (totalDays > 30) {
    totalDays -= 30;
    m++;
    if (m > 11) {
      m = 0;
      y++;
    }
  }
  const maxDayInRealMonth = new Date(y, m + 1, 0).getDate();
  const finalDay = Math.min(totalDays, maxDayInRealMonth);
  return new Date(y, m, finalDay);
}

function addMonthsRealCalendar(dateObj, monthsToAdd) {
  const totalMonths = dateObj.getMonth() + monthsToAdd;
  const targetYear = dateObj.getFullYear() + Math.floor(totalMonths / 12);
  const targetMonth = ((totalMonths % 12) + 12) % 12;
  const maxDay = new Date(targetYear, targetMonth + 1, 0).getDate();
  const day = Math.min(dateObj.getDate(), maxDay);
  return new Date(targetYear, targetMonth, day);
}

// Chuyển chế độ phụ trong Tab HSD
const subTabBtns = document.querySelectorAll('.sub-tab-btn');
const hsdCalcPanel = document.getElementById('hsd-mode-calc');
const hsdCheckPanel = document.getElementById('hsd-mode-check');

subTabBtns.forEach((btn) => {
  btn.onclick = () => {
    subTabBtns.forEach((b) => b.classList.remove('active'));
    btn.classList.add('active');
    const mode = btn.getAttribute('data-hsd-mode');
    hsdCalcPanel.classList.toggle('active', mode === 'calc');
    hsdCheckPanel.classList.toggle('active', mode === 'check');
  };
});

// Mode 2.1: Tính ngày HSD từ NSX
const nsxInput = document.getElementById('nsx-input');
const songayInput = document.getElementById('songay-input');
const chkTinhNgaySx = document.getElementById('tinh-ngay-sx');
const chkLichThucTe = document.getElementById('lich-thuc-te');
const ketQuaHsd = document.getElementById('ket-qua-hsd');
const hsdStatusBadge = document.getElementById('hsd-status-badge');
const lblNsx = document.getElementById('hsd-nsx-lbl');
const lblThoiHan = document.getElementById('hsd-thoihan-lbl');
const btnNsxToday = document.getElementById('btn-nsx-today');
const btnNsxYesterday = document.getElementById('btn-nsx-yesterday');
const unitBtns = document.querySelectorAll('#hsd-unit-toggle .unit-btn');
const presetBtns = document.querySelectorAll('#hsd-presets .chip-btn');

let hsdUnit = 'day'; // 'day' | 'month' | 'year'

function setHsdUnit(unit) {
  hsdUnit = unit;
  unitBtns.forEach((b) => b.classList.toggle('active', b.getAttribute('data-unit') === unit));
  const placeholders = { day: 'Ví dụ: 30', month: 'Ví dụ: 6', year: 'Ví dụ: 1' };
  songayInput.placeholder = placeholders[unit] || 'Ví dụ: 30';
  calculateHSD();
}

unitBtns.forEach((btn) => {
  btn.onclick = () => setHsdUnit(btn.getAttribute('data-unit'));
});

presetBtns.forEach((btn) => {
  btn.onclick = () => {
    vibrateDevice(10);
    const val = btn.getAttribute('data-val');
    const unit = btn.getAttribute('data-unit');
    songayInput.value = val;
    if (!nsxInput.value) {
      nsxInput.value = toInputDateString(getTodayLocal());
    }
    setHsdUnit(unit);
  };
});

if (btnNsxToday) {
  btnNsxToday.onclick = () => {
    nsxInput.value = toInputDateString(getTodayLocal());
    calculateHSD();
  };
}
if (btnNsxYesterday) {
  btnNsxYesterday.onclick = () => {
    const d = getTodayLocal();
    d.setDate(d.getDate() - 1);
    nsxInput.value = toInputDateString(d);
    calculateHSD();
  };
}

function calculateHSD() {
  const dateObj = parseLocalDate(nsxInput.value);
  const rawDuration = parseInt(songayInput.value, 10);

  if (!dateObj || isNaN(rawDuration) || rawDuration < 0) {
    ketQuaHsd.textContent = '--/--/----';
    lblNsx.textContent = dateObj ? formatDateObj(dateObj) : '...';
    lblThoiHan.textContent = '...';
    if (hsdStatusBadge) hsdStatusBadge.classList.add('hidden');
    return;
  }

  const unitLabel = hsdUnit === 'day' ? 'ngày' : hsdUnit === 'month' ? 'tháng' : 'năm';
  lblNsx.textContent = `${WEEKDAYS_VI[dateObj.getDay()]}, ${formatDateObj(dateObj)}`;
  lblThoiHan.textContent = `${rawDuration} ${unitLabel}`;

  let resultDate;
  if (hsdUnit === 'day') {
    let daysToAdd = rawDuration;
    if (chkTinhNgaySx.checked && daysToAdd > 0) daysToAdd -= 1;
    if (chkLichThucTe.checked) {
      resultDate = new Date(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDate() + daysToAdd);
    } else {
      resultDate = addDays30DayCalendar(dateObj, daysToAdd);
    }
  } else {
    const totalMonths = hsdUnit === 'year' ? rawDuration * 12 : rawDuration;
    if (chkLichThucTe.checked) {
      resultDate = addMonthsRealCalendar(dateObj, totalMonths);
      if (chkTinhNgaySx.checked && totalMonths > 0) {
        resultDate.setDate(resultDate.getDate() - 1);
      }
    } else {
      let daysToAdd = totalMonths * 30;
      if (chkTinhNgaySx.checked && daysToAdd > 0) daysToAdd -= 1;
      resultDate = addDays30DayCalendar(dateObj, daysToAdd);
    }
  }

  ketQuaHsd.textContent = formatDateObj(resultDate);

  if (hsdStatusBadge) {
    const diff = diffCalendarDays(getTodayLocal(), resultDate);
    const weekday = WEEKDAYS_VI[resultDate.getDay()];
    hsdStatusBadge.className = 'status-pill';
    if (diff < 0) {
      hsdStatusBadge.classList.add('pill-danger');
      hsdStatusBadge.textContent = `${weekday} · Quá hạn ${Math.abs(diff)} ngày`;
    } else if (diff === 0) {
      hsdStatusBadge.classList.add('pill-danger');
      hsdStatusBadge.textContent = `${weekday} · Hết hạn hôm nay!`;
    } else if (diff <= 7) {
      hsdStatusBadge.classList.add('pill-warn');
      hsdStatusBadge.textContent = `${weekday} · Cận date (còn ${diff} ngày)`;
    } else {
      hsdStatusBadge.classList.add('pill-safe');
      hsdStatusBadge.textContent = `${weekday} · Còn ${diff} ngày`;
    }
  }
}

nsxInput.addEventListener('change', calculateHSD);
songayInput.addEventListener('input', calculateHSD);
chkTinhNgaySx.addEventListener('change', calculateHSD);
chkLichThucTe.addEventListener('change', calculateHSD);

// Mode 2.2: Kiểm tra cận Date & % HSD còn lại
const checkHsdInput = document.getElementById('check-hsd-input');
const checkNsxInput = document.getElementById('check-nsx-input');
const btnClearCheckNsx = document.getElementById('btn-clear-check-nsx');
const checkDaysLeftEl = document.getElementById('check-days-left');
const checkStatusBadge = document.getElementById('check-status-badge');
const checkPercentWrap = document.getElementById('check-percent-wrap');
const checkPercentText = document.getElementById('check-percent-text');
const checkProgressBar = document.getElementById('check-progress-bar');
const checkHsdLbl = document.getElementById('check-hsd-lbl');
const checkTotalLbl = document.getElementById('check-total-lbl');
const checkUsedLbl = document.getElementById('check-used-lbl');

function calculateDateCheck() {
  const hsdDate = parseLocalDate(checkHsdInput.value);
  const nsxDate = parseLocalDate(checkNsxInput.value);

  if (!hsdDate) {
    checkDaysLeftEl.textContent = '-- ngày';
    checkStatusBadge.classList.add('hidden');
    checkPercentWrap.classList.add('hidden');
    checkHsdLbl.textContent = '...';
    checkTotalLbl.textContent = '...';
    checkUsedLbl.textContent = '...';
    return;
  }

  const today = getTodayLocal();
  const daysLeft = diffCalendarDays(today, hsdDate);

  checkHsdLbl.textContent = `${WEEKDAYS_VI[hsdDate.getDay()]}, ${formatDateObj(hsdDate)}`;

  if (daysLeft > 0) {
    checkDaysLeftEl.textContent = `Còn ${daysLeft} ngày`;
  } else if (daysLeft === 0) {
    checkDaysLeftEl.textContent = 'Hôm nay';
  } else {
    checkDaysLeftEl.textContent = `Quá ${Math.abs(daysLeft)} ngày`;
  }

  let statusClass = 'pill-safe';
  let statusText = 'Còn hạn sử dụng';

  if (daysLeft < 0) {
    statusClass = 'pill-danger';
    statusText = 'Đã hết hạn — Cần hủy / rút kệ';
  } else if (daysLeft === 0) {
    statusClass = 'pill-danger';
    statusText = 'Hết hạn trong hôm nay!';
  } else if (daysLeft <= 3) {
    statusClass = 'pill-danger';
    statusText = 'Cận date gấp (≤ 3 ngày)';
  } else if (daysLeft <= 7) {
    statusClass = 'pill-warn';
    statusText = 'Sắp hết hạn (≤ 7 ngày)';
  }

  if (nsxDate && diffCalendarDays(nsxDate, hsdDate) > 0) {
    const totalDays = diffCalendarDays(nsxDate, hsdDate);
    const usedDays = Math.max(0, diffCalendarDays(nsxDate, today));
    const remainPct = Math.max(0, Math.min(100, Math.round((daysLeft / totalDays) * 100)));

    checkTotalLbl.textContent = `${totalDays} ngày`;
    checkUsedLbl.textContent = `${usedDays} ngày (${Math.min(100, Math.round((usedDays / totalDays) * 100))}%)`;

    checkPercentWrap.classList.remove('hidden');
    checkPercentText.textContent = `${remainPct}%`;
    checkProgressBar.style.width = `${remainPct}%`;
    checkProgressBar.className = 'progress-bar';

    if (remainPct < 20) {
      checkProgressBar.classList.add('bar-danger');
      if (daysLeft > 0 && statusClass === 'pill-safe') {
        statusClass = 'pill-danger';
        statusText = `Cận date (chỉ còn ${remainPct}% HSD)`;
      }
    } else if (remainPct <= 50) {
      checkProgressBar.classList.add('bar-warn');
      if (daysLeft > 0 && statusClass === 'pill-safe') {
        statusClass = 'pill-warn';
        statusText = `Đã qua quá nửa HSD (còn ${remainPct}%)`;
      }
    }
  } else {
    checkPercentWrap.classList.add('hidden');
    checkTotalLbl.textContent = nsxDate ? 'NSX phải nhỏ hơn HSD' : 'Chưa nhập NSX';
    checkUsedLbl.textContent = '...';
  }

  checkStatusBadge.className = `status-pill ${statusClass}`;
  checkStatusBadge.textContent = statusText;
}

if (checkHsdInput) checkHsdInput.addEventListener('change', calculateDateCheck);
if (checkNsxInput) checkNsxInput.addEventListener('change', calculateDateCheck);
if (btnClearCheckNsx) {
  btnClearCheckNsx.onclick = () => {
    checkNsxInput.value = '';
    calculateDateCheck();
  };
}

// ================= LOGIC TAB 3: QUÉT MÃ QR & BARCODE =================
let html5QrCode = null;
let isScanning = false;
let qrHistory = loadStorage('qrHistory', []);
if (!Array.isArray(qrHistory)) qrHistory = [];

let lastScannedText = '';
let lastScannedTime = 0;

const qrResultBox = document.getElementById('qr-result-box');
const qrResultText = document.getElementById('qr-result-text');
const qrScanFlash = document.getElementById('qr-scan-flash');
const btnScan = document.getElementById('btn-scan');
const btnFlash = document.getElementById('btn-flash');
const btnScanFile = document.getElementById('btn-scan-file');
const qrFileInput = document.getElementById('qr-file-input');
const chkAutoCopy = document.getElementById('chk-auto-copy');
const zoomControl = document.getElementById('zoom-control');
const zoomSlider = document.getElementById('zoom-slider');
const zoomValueEl = document.getElementById('zoom-value');
const qrHistoryList = document.getElementById('qr-history-list');
const qrCountEl = document.getElementById('qr-count');
const qrSearchInput = document.getElementById('qr-search-input');
const btnCopyAllQr = document.getElementById('btn-copy-all-qr');
const btnClearQr = document.getElementById('btn-clear-qr');

let isFlashOn = false;

if (chkAutoCopy) {
  chkAutoCopy.checked = qrAutoCopy;
  chkAutoCopy.onchange = () => {
    qrAutoCopy = chkAutoCopy.checked;
    saveStorage('bhx_qr_auto_copy', qrAutoCopy);
    showToast(qrAutoCopy ? 'Đã bật tự động copy khi quét' : 'Đã tắt tự động copy');
  };
}

function triggerScanFlash() {
  if (!qrScanFlash) return;
  qrScanFlash.classList.add('active');
  setTimeout(() => qrScanFlash.classList.remove('active'), 220);
}

function renderQrHistory() {
  if (!qrHistoryList) return;
  if (qrCountEl) qrCountEl.textContent = String(qrHistory.length);
  if (qrSearchInput) {
    qrSearchInput.classList.toggle('hidden', qrHistory.length < 2);
  }

  const keyword = (qrSearchInput?.value || '').trim().toLowerCase();
  qrHistoryList.innerHTML = '';

  const filtered = qrHistory
    .map((item, idx) => ({ item, idx }))
    .filter(({ item }) => !keyword || String(item.text).toLowerCase().includes(keyword));

  if (filtered.length === 0) {
    const emptyLi = document.createElement('li');
    emptyLi.className = 'qr-empty';
    emptyLi.textContent = keyword ? 'Không tìm thấy mã phù hợp' : 'Chưa có mã nào được lưu';
    qrHistoryList.appendChild(emptyLi);
    return;
  }

  filtered.forEach(({ item, idx }) => {
    const li = document.createElement('li');
    li.className = 'qr-item';
    if (item.copied) li.classList.add('copied');

    const contentDiv = document.createElement('div');
    contentDiv.className = 'qr-item-content';

    const timeDiv = document.createElement('div');
    timeDiv.className = 'qr-item-time';
    timeDiv.appendChild(document.createTextNode(item.time || ''));

    if (item.count && item.count > 1) {
      const countSpan = document.createElement('span');
      countSpan.className = 'qr-count-tag';
      countSpan.textContent = `×${item.count}`;
      timeDiv.appendChild(countSpan);
    }

    if (item.copied) {
      const copiedSpan = document.createElement('span');
      copiedSpan.className = 'qr-copied-tag';
      copiedSpan.textContent = '✓ Đã Copy';
      timeDiv.appendChild(copiedSpan);
    }

    const textDiv = document.createElement('div');
    textDiv.className = 'qr-item-text';
    textDiv.textContent = item.text; // An toàn chống XSS

    contentDiv.appendChild(timeDiv);
    contentDiv.appendChild(textDiv);

    li.onclick = async () => {
      if (await copyToClipboard(item.text)) {
        playBeep(1400, 0.07);
        vibrateDevice(15);
        qrHistory[idx].copied = true;
        saveStorage('qrHistory', qrHistory);
        renderQrHistory();
        showToast('Đã copy mã!');
      } else {
        showToast('Không thể sao chép mã');
      }
    };

    const delBtn = document.createElement('button');
    delBtn.type = 'button';
    delBtn.className = 'del-btn';
    delBtn.textContent = 'Xóa';
    delBtn.onclick = (e) => {
      e.stopPropagation();
      qrHistory.splice(idx, 1);
      saveStorage('qrHistory', qrHistory);
      renderQrHistory();
    };

    li.appendChild(contentDiv);
    li.appendChild(delBtn);
    qrHistoryList.appendChild(li);
  });
}

async function onScanSuccess(decodedText, _decodedResult, skipDebounce = false) {
  const now = Date.now();
  if (!skipDebounce && decodedText === lastScannedText && now - lastScannedTime < 2000) {
    return;
  }

  lastScannedText = decodedText;
  lastScannedTime = now;

  triggerScanFlash();
  playBeep(1500, 0.09);
  vibrateDevice([35, 25, 35]);
  qrResultText.textContent = decodedText;

  const d = new Date();
  const timeString = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')} ${d.getDate()}/${d.getMonth() + 1}/${d.getFullYear()}`;

  let autoCopied = false;
  if (qrAutoCopy) {
    autoCopied = await copyToClipboard(decodedText);
    if (autoCopied) showToast(`Đã quét & copy: ${decodedText}`);
  } else {
    showToast('Quét thành công!');
  }

  // Gom mã trùng lặp kèm bộ đếm số lần quét
  const existingIdx = qrHistory.findIndex((entry) => entry.text === decodedText);
  if (existingIdx !== -1) {
    const existing = qrHistory.splice(existingIdx, 1)[0];
    qrHistory.unshift({
      text: decodedText,
      time: timeString,
      copied: autoCopied,
      count: (existing.count || 1) + 1
    });
  } else {
    qrHistory.unshift({ text: decodedText, time: timeString, copied: autoCopied, count: 1 });
  }

  if (qrHistory.length > 100) qrHistory.pop();
  saveStorage('qrHistory', qrHistory);
  renderQrHistory();
}

function getQrInstance() {
  if (typeof Html5Qrcode === 'undefined') {
    showToast('Chưa tải được thư viện quét mã (cần mạng lần đầu).');
    return null;
  }
  if (!html5QrCode) {
    html5QrCode = new Html5Qrcode('qr-reader', {
      experimentalFeatures: {
        useBarCodeDetectorIfSupported: true
      }
    });
  }
  return html5QrCode;
}

function resetCameraControls() {
  isFlashOn = false;
  if (btnFlash) {
    btnFlash.classList.add('hidden');
    btnFlash.textContent = '⚡ BẬT ĐÈN FLASH';
  }
  if (zoomControl) zoomControl.classList.add('hidden');
}

function startScan() {
  if (isScanning) return;
  const instance = getQrInstance();
  if (!instance) return;

  btnScan.textContent = 'Đang mở camera...';
  btnScan.disabled = true;

  const formatsToSupport = [
    Html5QrcodeSupportedFormats.QR_CODE,
    Html5QrcodeSupportedFormats.EAN_13,
    Html5QrcodeSupportedFormats.EAN_8,
    Html5QrcodeSupportedFormats.CODE_128,
    Html5QrcodeSupportedFormats.CODE_39,
    Html5QrcodeSupportedFormats.UPC_A,
    Html5QrcodeSupportedFormats.UPC_E
  ];

  instance
    .start(
      { facingMode: 'environment' },
      {
        fps: 30,
        qrbox: (videoWidth) => ({ width: Math.floor(videoWidth * 0.92), height: 220 }),
        formatsToSupport,
        disableFlip: false
      },
      onScanSuccess,
      () => {}
    )
    .then(() => {
      isScanning = true;
      btnScan.textContent = 'TẮT CAMERA';
      btnScan.disabled = false;
      btnScan.classList.add('scanning');

      try {
        const capabilities = instance.getRunningTrackCapabilities();
        if (capabilities.torch && btnFlash) {
          btnFlash.classList.remove('hidden');
        }
        if (capabilities.zoom && zoomControl && zoomSlider) {
          zoomSlider.min = capabilities.zoom.min || 1;
          zoomSlider.max = Math.min(capabilities.zoom.max || 5, 6);
          zoomSlider.step = capabilities.zoom.step || 0.1;
          zoomSlider.value = capabilities.zoom.min || 1;
          if (zoomValueEl) zoomValueEl.textContent = `${Number(zoomSlider.value).toFixed(1)}x`;
          zoomControl.classList.remove('hidden');
        }
      } catch (e) {}
    })
    .catch((err) => {
      console.error('Lỗi camera:', err);
      showToast('Không thể mở camera! Kiểm tra quyền hoặc HTTPS.', 3000);
      btnScan.textContent = 'BẬT CAMERA QUÉT';
      btnScan.disabled = false;
    });
}

function stopScan() {
  if (html5QrCode && isScanning) {
    return html5QrCode
      .stop()
      .then(() => {
        isScanning = false;
        resetCameraControls();
        btnScan.textContent = 'BẬT CAMERA QUÉT';
        btnScan.classList.remove('scanning');
      })
      .catch((err) => console.error(err));
  }
  return Promise.resolve();
}

if (btnScan) {
  btnScan.onclick = () => {
    if (isScanning) stopScan();
    else startScan();
  };
}

if (btnFlash) {
  btnFlash.onclick = () => {
    if (!html5QrCode || !isScanning) return;
    isFlashOn = !isFlashOn;
    html5QrCode
      .applyVideoConstraints({
        advanced: [{ torch: isFlashOn }]
      })
      .then(() => {
        btnFlash.textContent = isFlashOn ? '⚡ TẮT ĐÈN FLASH' : '⚡ BẬT ĐÈN FLASH';
      })
      .catch(() => {
        isFlashOn = !isFlashOn;
        showToast('Thiết bị không hỗ trợ đèn Flash');
      });
  };
}

if (zoomSlider) {
  zoomSlider.oninput = () => {
    const z = parseFloat(zoomSlider.value);
    if (zoomValueEl) zoomValueEl.textContent = `${z.toFixed(1)}x`;
    if (html5QrCode && isScanning) {
      html5QrCode.applyVideoConstraints({ advanced: [{ zoom: z }] }).catch(() => {});
    }
  };
}

// Quét mã từ ảnh trong thư viện
if (btnScanFile && qrFileInput) {
  btnScanFile.onclick = () => qrFileInput.click();
  qrFileInput.onchange = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const instance = getQrInstance();
    if (!instance) return;

    await stopScan();
    try {
      const decodedText = await instance.scanFile(file, false);
      onScanSuccess(decodedText, null, true);
    } catch (err) {
      showToast('Không nhận diện được mã trong ảnh này!', 2500);
    } finally {
      qrFileInput.value = '';
    }
  };
}

// Chạm kết quả mới nhất để copy
if (qrResultBox) {
  qrResultBox.onclick = async () => {
    const text = qrResultText.textContent;
    if (!text || text === 'Chưa quét mã nào') return;
    if (await copyToClipboard(text)) {
      playBeep(1400, 0.07);
      vibrateDevice(15);
      showToast('Đã copy kết quả mới nhất!');
    }
  };
}

if (qrSearchInput) {
  qrSearchInput.addEventListener('input', renderQrHistory);
}

if (btnCopyAllQr) {
  btnCopyAllQr.onclick = async () => {
    if (qrHistory.length === 0) {
      showToast('Danh sách đang trống');
      return;
    }
    const allText = qrHistory.map((item) => item.text).join('\n');
    if (await copyToClipboard(allText)) {
      playBeep(1400, 0.07);
      vibrateDevice(15);
      showToast(`Đã copy tất cả ${qrHistory.length} mã!`);
    } else {
      showToast('Không thể sao chép danh sách');
    }
  };
}

if (btnClearQr) {
  btnClearQr.onclick = () => {
    if (qrHistory.length === 0) return;
    if (confirm('Bạn có chắc muốn xóa toàn bộ danh sách mã đã quét?')) {
      qrHistory = [];
      saveStorage('qrHistory', qrHistory);
      if (qrSearchInput) qrSearchInput.value = '';
      renderQrHistory();
      qrResultText.textContent = 'Chưa quét mã nào';
      showToast('Đã xóa toàn bộ lịch sử quét');
    }
  };
}

// ================= TÍNH NĂNG GIỮ MÀN HÌNH (WAKE LOCK) =================
let wakeLock = null;
const wakeLockIndicator = document.getElementById('wake-lock-indicator');

function updateWakeLockStatus(isSuccess) {
  if (wakeLockIndicator) {
    wakeLockIndicator.classList.toggle('status-green', isSuccess);
    wakeLockIndicator.classList.toggle('status-red', !isSuccess);
  }
  if (menuWakeLock) {
    menuWakeLock.innerHTML = isSuccess
      ? '💡 Giữ sáng: <span style="color:var(--bhx-green)">ĐANG BẬT</span>'
      : '💡 Giữ sáng: ĐANG TẮT (Bấm để bật)';
  }
}

async function requestWakeLock(notifyUser = false) {
  try {
    if ('wakeLock' in navigator) {
      const timeoutMs = 5000;
      wakeLock = await Promise.race([
        navigator.wakeLock.request('screen'),
        new Promise((_, reject) =>
          setTimeout(() => reject(new Error('Wake lock request timeout')), timeoutMs)
        )
      ]);
      updateWakeLockStatus(true);
      if (notifyUser) showToast('Đã bật giữ sáng màn hình');
      wakeLock.addEventListener('release', () => {
        wakeLock = null;
        updateWakeLockStatus(false);
      });
    } else {
      updateWakeLockStatus(false);
      if (notifyUser) showToast('Trình duyệt không hỗ trợ giữ sáng màn hình');
    }
  } catch (err) {
    wakeLock = null;
    updateWakeLockStatus(false);
    if (notifyUser) showToast('Không thể bật giữ sáng màn hình');
  }
}

if (menuWakeLock) {
  menuWakeLock.onclick = () => {
    fabDropdown.classList.add('hidden');
    if (wakeLock) {
      wakeLock.release().catch(() => {});
      showToast('Đã tắt giữ sáng màn hình');
    } else {
      requestWakeLock(true);
    }
  };
}

document.addEventListener(
  'click',
  () => {
    if (!wakeLock) requestWakeLock(false);
  },
  { once: true }
);
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible' && !wakeLock) requestWakeLock(false);
});

// ================= ĐĂNG KÝ SERVICE WORKER (PWA OFFLINE) =================
if ('serviceWorker' in navigator && location.protocol.startsWith('http')) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  });
}

// ================= KHỞI CHẠY KHI TẢI TRANG =================
applyTheme();
updateMenuLabels();
updateWakeLockStatus(false);
initDiscountButtons();
updateDisplay();
renderPriceHistory();
renderQrHistory();

// Mặc định NSX là hôm nay để bấm preset tính ngay
if (nsxInput && !nsxInput.value) {
  nsxInput.value = toInputDateString(getTodayLocal());
}
