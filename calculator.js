// ===== 숫자 포맷 =====
function fmt(n) {
  return Math.round(n).toLocaleString('ko-KR') + '원';
}

// ===== 입력 필드 자동 콤마 =====
['salary', 'nontax'].forEach(id => {
  const el = document.getElementById(id);
  el.addEventListener('input', function () {
    const raw = this.value.replace(/[^0-9]/g, '');
    this.value = raw ? Number(raw).toLocaleString('ko-KR') : '';
  });
});

// 연봉별 페이지에서 ?salary=35000000 으로 들어오면 값을 채우고 바로 계산
window.addEventListener('DOMContentLoaded', function () {
  const s = parseInt(new URLSearchParams(location.search).get('salary'), 10);
  if (s >= 1_000_000 && s <= 1_000_000_000) {
    document.getElementById('salary').value = s.toLocaleString('ko-KR');
    calculate();
  }
});

// Enter 키로 계산
document.addEventListener('keydown', function (e) {
  if (e.key === 'Enter') calculate();
});

// ===== 소득세 계산 (2024년 기준) =====
function calcIncomeTax(annualSalary, monthlyNontax, dependents) {
  const annualNontax = monthlyNontax * 12;

  // 과세 급여
  const taxableIncome = Math.max(annualSalary - annualNontax, 0);

  // 근로소득공제
  let workDeduction;
  if (taxableIncome <= 5_000_000) {
    workDeduction = taxableIncome * 0.70;
  } else if (taxableIncome <= 15_000_000) {
    workDeduction = 3_500_000 + (taxableIncome - 5_000_000) * 0.40;
  } else if (taxableIncome <= 45_000_000) {
    workDeduction = 7_500_000 + (taxableIncome - 15_000_000) * 0.15;
  } else if (taxableIncome <= 100_000_000) {
    workDeduction = 12_000_000 + (taxableIncome - 45_000_000) * 0.05;
  } else {
    workDeduction = 14_750_000 + (taxableIncome - 100_000_000) * 0.02;
  }
  workDeduction = Math.min(workDeduction, 20_000_000);

  // 근로소득금액
  const earnedIncome = taxableIncome - workDeduction;

  // 기본공제 (부양가족 1인당 150만원)
  const basicDeduction = Math.min(dependents, 6) * 1_500_000;

  // 과세표준
  const taxBase = Math.max(earnedIncome - basicDeduction, 0);

  // 산출세액 (2024년 세율)
  let tax;
  if (taxBase <= 14_000_000) {
    tax = taxBase * 0.06;
  } else if (taxBase <= 50_000_000) {
    tax = 840_000 + (taxBase - 14_000_000) * 0.15;
  } else if (taxBase <= 88_000_000) {
    tax = 6_240_000 + (taxBase - 50_000_000) * 0.24;
  } else if (taxBase <= 150_000_000) {
    tax = 15_360_000 + (taxBase - 88_000_000) * 0.35;
  } else if (taxBase <= 300_000_000) {
    tax = 37_060_000 + (taxBase - 150_000_000) * 0.38;
  } else if (taxBase <= 500_000_000) {
    tax = 94_060_000 + (taxBase - 300_000_000) * 0.40;
  } else if (taxBase <= 1_000_000_000) {
    tax = 174_060_000 + (taxBase - 500_000_000) * 0.42;
  } else {
    tax = 384_060_000 + (taxBase - 1_000_000_000) * 0.45;
  }

  // 근로소득세액공제
  let credit;
  if (tax <= 1_300_000) {
    credit = tax * 0.55;
  } else {
    credit = 715_000 + (tax - 1_300_000) * 0.30;
  }

  // 세액공제 한도
  let creditLimit;
  if (taxableIncome <= 33_000_000) {
    creditLimit = 740_000;
  } else if (taxableIncome <= 70_000_000) {
    creditLimit = 660_000;
  } else {
    creditLimit = 500_000;
  }
  credit = Math.min(credit, creditLimit);

  return Math.max(tax - credit, 0);
}

// ===== 메인 계산 함수 =====
let chartInstance = null;

function calculate() {
  const salaryRaw = document.getElementById('salary').value.replace(/,/g, '');
  const nontaxRaw = document.getElementById('nontax').value.replace(/,/g, '');
  const dependents = parseInt(document.getElementById('dependents').value);

  const salary = parseInt(salaryRaw) || 0;
  const nontax = parseInt(nontaxRaw) || 0;

  if (!salary || salary < 1_000_000) {
    alert('연봉을 올바르게 입력해주세요. (최소 100만원)');
    return;
  }
  if (salary > 1_000_000_000) {
    alert('연봉이 너무 큽니다. (최대 10억원)');
    return;
  }

  const monthlyGross = Math.round(salary / 12);
  const monthlyTaxable = Math.max(monthlyGross - nontax, 0);

  // 국민연금: 기준소득월액 하한 410,000 / 상한 6,590,000 (2026.7~2027.6)
  const pensionBase = Math.min(Math.max(monthlyTaxable, 410_000), 6_590_000);
  const pension = Math.round(pensionBase * 0.05);

  // 건강보험 3.595% (2027년 동결)
  const health = Math.round(monthlyTaxable * 0.03595);

  // 장기요양보험: 소득 대비 0.9994% = 건강보험료의 13.90% (2027)
  const care = Math.round(health * 0.139);

  // 고용보험 1.0% (2027년 인상)
  const employment = Math.round(monthlyTaxable * 0.01);

  // 소득세 / 지방소득세
  const annualIncomeTax = calcIncomeTax(salary, nontax, dependents);
  const monthlyIncomeTax = Math.round(annualIncomeTax / 12);
  const localTax = Math.round(monthlyIncomeTax * 0.10);

  // 합계
  const totalDeduction = pension + health + care + employment + monthlyIncomeTax + localTax;
  const monthlyNet = monthlyGross - totalDeduction;
  const yearlyNet = monthlyNet * 12;
  const netRatio = Math.round((monthlyNet / monthlyGross) * 100);

  // ===== 결과 표시 =====
  document.getElementById('monthlyNet').textContent = fmt(monthlyNet);
  document.getElementById('yearlyNet').textContent = fmt(yearlyNet);
  document.getElementById('totalDeduction').textContent = fmt(totalDeduction);
  document.getElementById('chartCenterPct').textContent = netRatio + '%';

  // 공제 내역 리스트
  const items = [
    { label: '국민연금', amount: pension, color: '#6366F1' },
    { label: '건강보험', amount: health, color: '#F59E0B' },
    { label: '장기요양보험', amount: care, color: '#10B981' },
    { label: '고용보험', amount: employment, color: '#3B82F6' },
    { label: '소득세', amount: monthlyIncomeTax, color: '#EF4444' },
    { label: '지방소득세', amount: localTax, color: '#EC4899' },
  ];

  const ul = document.getElementById('breakdownList');
  ul.innerHTML = items.map(item => `
    <li>
      <span class="item-label">
        <span class="color-dot" style="background:${item.color}"></span>
        ${item.label}
      </span>
      <span class="item-amount">${fmt(item.amount)}</span>
    </li>
  `).join('');

  // ===== 차트 =====
  if (chartInstance) chartInstance.destroy();

  const ctx = document.getElementById('myChart').getContext('2d');
  chartInstance = new Chart(ctx, {
    type: 'doughnut',
    data: {
      labels: ['실수령액', ...items.map(i => i.label)],
      datasets: [{
        data: [monthlyNet, ...items.map(i => i.amount)],
        backgroundColor: ['#2563EB', ...items.map(i => i.color)],
        borderWidth: 2,
        borderColor: '#ffffff',
        hoverOffset: 6,
      }]
    },
    options: {
      cutout: '65%',
      plugins: {
        legend: { display: false },
        tooltip: {
          callbacks: {
            label: function (ctx) {
              return ' ' + ctx.label + ': ' + Math.round(ctx.raw).toLocaleString('ko-KR') + '원';
            }
          }
        }
      },
      animation: { duration: 600, easing: 'easeInOutQuart' },
    }
  });

  // 결과 카드 표시
  const resultCard = document.getElementById('resultCard');
  resultCard.style.display = 'block';
  setTimeout(() => {
    resultCard.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }, 50);
}
