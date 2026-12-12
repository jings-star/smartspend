"""Builds data/training_data.csv: labelled example transactions (text, category, type).
Edit / add rows to the CSV to improve the model, then run `python train.py`."""
import csv, random

random.seed(7)

E = {  # expense categories -> example merchants / phrases
 "Food": """starbucks;mcdonalds;mcd;kfc;burger king;pizza hut;dominos;subway;texas chicken;nasi lemak;nasi kandar;roti canai;mamak;kopitiam;lunch;dinner;breakfast;supper;teh tarik;bubble tea;boba;tealive;gong cha;chatime;zus coffee;old town white coffee;sushi king;grabfood;foodpanda;shopeefood;char kuey teow;laksa;cendol;ayam penyet;restaurant;cafe;coffee;dim sum;wantan mee;pan mee;bakery;ramen;western food;hawker;food court;nasi campur;mixed rice;satay;ice cream;secret recipe;dunkin;j.co;the chicken rice shop;sushi zanmai""",
 "Groceries": """tesco;lotus's;lotus;aeon;aeon big;mydin;99 speedmart;giant;econsave;jaya grocer;village grocer;cold storage;nsk;kk mart;7-eleven;family mart;grocery;groceries;supermarket;wet market;pasar;pasar malam;vegetables;fruits;chicken and fish;eggs and milk;cooking oil;rice 10kg;sugar flour;mydin hypermarket;daily needs;fresh market;frozen food;ninjamart""",
 "Transport": """grab;grab car;bolt;indrive;petrol;petronas;shell;petron;caltex;bhp;fuel;parking;toll;touch n go;tng reload;mrt;lrt;ktm;komuter;bus;rapid kl;go kl;taxi;uber;train ticket;ets ticket;flight;airasia;grab to campus;car wash;car service;motorcycle service;tyre change;road tax;ride home;monorail;ev charging;gentari""",
 "Shopping": """shopee;lazada;zalora;uniqlo;h&m;mr diy;mall;clothes;shoes;nike;adidas;sephora order;pavilion;mid valley;sunway pyramid;ikea;decathlon;watch;bag;handbag;shirt;dress;sneakers;tiktok shop;amazon;online shopping;electronics;gadget;phone case;earphones;harvey norman;popular bookstore gift;daiso;miniso;jusco;parkson""",
 "Entertainment": """netflix;spotify;disney plus;youtube premium;hbo go;tgv;gsc;cinema;movie;movie ticket;concert;steam;game;mobile legends top up;genshin;playstation;nintendo;karaoke;bowling;theme park;sunway lagoon;genting;arcade;astro go;viu;apple music;twitch;gym game night;escape room;museum;zoo;festival ticket;ticket2u""",
 "Bills": """tnb;electric;electricity bill;syabas;air selangor;water bill;indah water;internet;wifi;unifi;time fibre;maxis fibre;astro;astro bill;utilities;gas bill;sewerage;quit rent;assessment tax;mcmc;bill payment;monthly bill;streamyx;bank charges;service fee;annual card fee;credit card annual fee""",
 "Phone & Data": """maxis;celcom;digi;u mobile;umobile;yes 5g;hotlink;prepaid;top up;topup;reload;data plan;mobile plan;phone bill;postpaid;tune talk;redone;buzzme;xox;unifi mobile;roaming""",
 "Health": """clinic;pharmacy;guardian pharmacy;caring pharmacy;watsons medicine;doctor;doctor visit;medicine;hospital;dental;dentist;teeth cleaning;optometrist;glasses;spectacles;contact lenses;vitamins;supplements;physiotherapy;blood test;health screening;klinik;panadol;cough syrup;specialist;prince court;pantai hospital;gleneagles;kpj;medical checkup;vaccine;x-ray""",
 "Personal Care": """salon;haircut;barber;hair colour;manicure;pedicure;nail art;skincare;facial;spa;massage;watsons;sephora;cosmetics;makeup;perfume;shampoo;body wash;sunscreen;lotion;waxing;laundry;dry cleaning;shaving;toothpaste;hair treatment;eyelash extension;bath and body works;the body shop""",
 "Education": """tuition;tuition fee;school fee;school;college;university;course;online course;udemy;coursera;exam fee;stationery;book;textbook;kinokuniya;popular bookstore;mph;workbook;class fee;tutor;english class;music lesson;swimming lesson;workshop;seminar;certification;ielts;muet;exam;school uniform;school bus;pta fee;kumon""",
 "Tuition & Fees": """semester fee;tuition fees;university fees;registration fee;hostel fee;course fee;student fees;admission fee;resit fee;graduation fee;library fine;lab fee;convocation;campus fee;enrolment""",
 "Books & Supplies": """textbook;reference books;stationery;pens;notebooks;printing;photocopy;binding;thesis printing;art supplies;calculator;lab coat;drawing kit;a4 paper;usb thumbdrive;highlighters""",
 "Rent": """rent;house rent;room rent;monthly rent;landlord;rental;tenancy;apartment rent;condo rent;hostel rent;deposit;rent payment;bilik sewa;sewa rumah;mortgage;home loan""",
 "Insurance": """insurance;takaful;aia;prudential;great eastern;allianz;etiqa;manulife;life insurance;car insurance;medical card;premium;motor takaful;travel insurance;health insurance;zurich;hong leong assurance""",
 "Loan Repayment": """loan;loan repayment;instalment;installment;car loan;study loan repayment;ptptn repayment;bayar ptptn;personal loan;credit card payment;bnpl;atome;spaylater;grab paylater;hire purchase;housing loan;monthly instalment;maybank loan""",
 "Tax": """tax;income tax;lhdn;zakat;zakat fitrah;road tax;quit rent;cukai;tax payment;gst;sst;cukai pendapatan;cukai tanah;fidyah""",
 "Family Support": """parents;mum;dad;family support;support parents;give mom;give dad;allowance for parents;sibling;sister;brother;grandparents;remittance;send money home;duit belanja;adik;family;relatives;donation family""",
}

I = {  # income categories
 "Salary": """salary;monthly salary;gaji;payroll;pay;company salary;wages;salary credited;epf employer;pay day;gaji bulan;salary march;basic pay;gaji bersih""",
 "Allowance": """allowance;pocket money;monthly allowance;parents allowance;duit poket;weekly allowance;allowance from mom;allowance from dad;belanja;duit saku""",
 "Gift": """gift;angpao;duit raya;red packet;birthday money;wedding money;present received;hadiah;gift from aunt;ang pow;raya money;cash gift;sagu hati""",
 "Part-time job": """part time;part time job;wage;shift;weekend job;cafe shift;tutoring income;waiter pay;barista pay;promoter pay;retail job;delivery rider income;event crew;invigilator;research assistant pay;part-time salary""",
 "Scholarship": """scholarship;bursary;stipend;jpa;mara;khazanah;yayasan;study grant;biasiswa;tuition waiver;sponsorship;university bursary;education grant""",
 "Study loan": """ptptn;ptptn disbursement;study loan;ptptn loan received;education loan;student loan;pinjaman ptptn;loan disbursement;ptptn semester;ptptn credited""",
 "Freelance": """freelance;commission;gig;side project;design project;logo job;translation job;writing job;client payment;upwork;fiverr;web dev project;photography gig;video edit;contract work;consulting fee""",
 "Bonus": """bonus;incentive;year end bonus;performance bonus;cny bonus;hari raya bonus;kpi bonus;annual bonus;profit share;ex gratia;13th month""",
 "Business": """business;sales;shop sales;online store sales;customer payment;shopee sales;bazaar sales;stall income;revenue;business income;dropship profit;catering income;sales today;pasar malam sales""",
 "Investment": """dividend;interest;stock;shares profit;unit trust;asnb;asb;fixed deposit;fd interest;etf;crypto profit;bank interest;rental income;gold sale;stashaway;versa;wahed;bursa""",
}

templates = ["{x}", "{x}", "{x}", "{x} {a}", "{x} rm{a}", "{x} RM{a}", "paid {x}", "{x} payment", "{x} today", "{x} - {y}", "{x} {a}", "{x} bill"]
extras = ["kl","pj","subang","shah alam","bangi","rawang","sunway","usj","cheras","klcc"]

def amt(): return random.choice(["8","12.50","18.90","25","45","120","3.20","60","250","15"])

rows = []
def add(d, typ):
    for cat, phrases in d.items():
        for p in phrases.split(";"):
            p = p.strip()
            if not p: continue
            for t in random.sample(templates, 4):
                txt = t.format(x=p, a=amt(), y=random.choice(extras))
                rows.append((txt, cat, typ))
            rows.append((p, cat, typ))
add(E, "expense"); add(I, "income")
random.shuffle(rows)
with open("data/training_data.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f); w.writerow(["text","category","type"]); w.writerows(rows)
print(len(rows), "rows")
