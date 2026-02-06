from fastapi import FastAPI, Request, Form
from fastapi.templating import Jinja2Templates
from fastapi.responses import HTMLResponse, RedirectResponse
from database import db  # Import our new database instance
import os


app = FastAPI()
templates = Jinja2Templates(directory="templates")

ADMIN_USER = "Admin"
ADMIN_PASS = "12345"

from fastapi.staticfiles import StaticFiles
app.mount("/uploads", StaticFiles(directory="uploads"), name="uploads")

@app.get("/", response_class=HTMLResponse)
async def login_page(request: Request):
    return templates.TemplateResponse("admin_login.html", {"request": request})

@app.post("/login")
async def do_login(username: str = Form(...), password: str = Form(...)):
    if username == ADMIN_USER and password == ADMIN_PASS:
        return RedirectResponse(url="/dashboard", status_code=303)
    return HTMLResponse("<h2>Invalid Credentials. <a href='/'>Try again</a></h2>")

@app.get("/dashboard", response_class=HTMLResponse)
async def dashboard(request: Request):
    # Core Stats
    total_students = db.users.count_documents({})
    total_bins = db.dustbins.count_documents({})
    warning_count = db.waste_logs.count_documents({"is_valid": False})
    complaint_count = db.complaints.count_documents({"status": "open"})
    
    # --- NEW: Chart Data Logic ---
    # 1. Collection Trend (Last 7 Days)
    now = time.time()
    day_seconds = 86400
    labels = []
    collection_data = []
    
    for i in range(6, -1, -1):
        day_start = now - (i + 1) * day_seconds
        day_end = now - i * day_seconds
        count = db.waste_logs.count_documents({"timestamp": {"$gte": day_start, "$lt": day_end}, "is_valid": True})
        
        # Format label (e.g., "Feb 05")
        labels.append(datetime.fromtimestamp(day_end).strftime('%b %d'))
        collection_data.append(count)

    # 2. Bin Status Distribution
    bin_status_counts = [
        db.dustbins.count_documents({"status": "Healthy"}),
        db.dustbins.count_documents({"status": "Warning"}),
        db.dustbins.count_documents({"status": "Full"})
    ]

    return templates.TemplateResponse("dashboard.html", {
        "request": request,
        "student_count": total_students,
        "bin_count": total_bins,
        "warning_count": warning_count,
        "complaint_count": complaint_count,
        "chart_labels": labels,
        "chart_data": collection_data,
        "bin_status_data": bin_status_counts
    })

# --- NAVIGATION ROUTES (PLACEHOLDERS) ---

@app.get("/manage-dustbins", response_class=HTMLResponse)
async def manage_bins(request: Request):
    bins = list(db.dustbins.find({}, {"_id": 0}))
    return templates.TemplateResponse("manage_bins.html", {"request": request, "bins": bins})

@app.get("/leaderboard", response_class=HTMLResponse)
async def view_leaderboard(request: Request):
    # Fetch all students sorted by score
    students = list(db.users.find({}, {"_id": 0}).sort("carbon_score", -1))
    
    # NEW: Calculate aggregate campus impact for the "interesting" stats bar
    total_campus_impact = sum(s.get('carbon_score', 0) for s in students)
    total_items = sum(s.get('total_items', 0) for s in students)

    return templates.TemplateResponse("leaderboard.html", {
        "request": request, 
        "students": students,
        "total_impact": round(total_campus_impact, 2),
        "total_items": total_items
    })

@app.get("/warnings", response_class=HTMLResponse)
async def view_warnings(request: Request):
    # Fetch all logs where 'is_valid' is False, sorted by latest
    warnings = list(db.waste_logs.find({"is_valid": False}).sort("timestamp", -1))
    
    # Convert ObjectIDs to strings for Jinja compatibility
    for w in warnings:
        w["_id"] = str(w["_id"])
        # Format timestamp for display
        w["formatted_time"] = datetime.fromtimestamp(w['timestamp']).strftime('%Y-%m-%d %I:%M %p')

    return templates.TemplateResponse("warnings.html", {
        "request": request, 
        "warnings": warnings
    })


from fastapi import Body

# --- STUDENT API ROUTES ---

@app.post("/api/register")
async def api_register(payload: dict = Body(...)):
    """
    Handles Student Registration from Flutter
    Payload: {"usn": "...", "password": "...", "phone": "...", "name": "..."}
    """
    usn = payload.get("usn")
    
    # Check if user already exists
    if db.users.find_one({"usn": usn}):
        return {"status": "error", "message": "USN already registered"}
    
    new_user = {
        "usn": usn,
        "name": payload.get("name"),
        "password": payload.get("password"),
        "phone": payload.get("phone"),
        "carbon_score": 0.0,
        "total_items": 0,
        "vouchers": []
    }
    
    db.users.insert_one(new_user)
    print(f"👤 New Student Registered: {usn}")
    return {"status": "success", "message": "Account created successfully"}

@app.post("/api/login")
async def api_login(payload: dict = Body(...)):
    """
    Handles Student Login from Flutter
    Payload: {"usn": "...", "password": "..."}
    """
    usn = payload.get("usn")
    password = payload.get("password")
    
    user = db.users.find_one({"usn": usn, "password": password}, {"_id": 0})
    
    if user:
        print(f"🔑 Student Logged In: {usn}")
        return {
            "status": "success", 
            "message": "Login successful",
            "user_data": user
        }
    else:
        return {"status": "error", "message": "Invalid USN or Password"}

from datetime import datetime, timedelta
import pytz

IST = pytz.timezone('Asia/Kolkata')

def get_ist_now():
    return datetime.now(IST)

@app.get("/api/profile/{usn}")
async def get_profile(usn: str):
    user = db.users.find_one({"usn": usn}, {"_id": 0})
    if not user: return {"status": "error", "message": "User not found"}

    one_week_ago = (datetime.now(IST) - timedelta(days=7)).timestamp()
    
    # Fetch Weekly Impact
    weekly_logs = list(db.waste_logs.find({
        "usn": usn, 
        "timestamp": {"$gte": one_week_ago},
        "is_valid": True
    }))
    user["weekly_score"] = sum(log.get("score_impact", 0) for log in weekly_logs)

    # Fetch Warnings with Image Paths
    warnings = list(db.waste_logs.find({
        "usn": usn, 
        "is_valid": False
    }, {"_id": 0}).sort("timestamp", -1))
    
    user["weekly_warnings"] = [w for w in warnings if w['timestamp'] >= one_week_ago]
    user["all_warnings"] = warnings 

    return user



@app.get("/bin/verify/{usn}")
async def verify_student_for_bin(usn: str):
    user = db.users.find_one({"usn": usn}, {"_id": 0, "name": 1})
    if user:
        return {"status": "success", "name": user['name']}
    return {"status": "error", "message": "Student not found"}

from ultralytics import YOLO
from fastapi import File, UploadFile
import time
import shutil
import random

# Load the model from your specific project path
model = YOLO("models/waste_model_v2.pt")

@app.get("/bin", response_class=HTMLResponse)
async def bin_interface(request: Request):
    return templates.TemplateResponse("bin_scanner.html", {"request": request})

# --- STEP 1 & 2: Verify or Auto-Register ---
@app.get("/bin/check-user/{usn}")
async def check_user(usn: str):
    user = db.users.find_one({"usn": usn})
    if user:
        return {"status": "exists", "name": user.get("name", usn)}
    else:
        # If not found, return "new" to trigger confirmation in UI
        return {"status": "new", "usn": usn}

@app.post("/bin/auto-register")
async def auto_register(usn: str = Form(...)):
    new_user = {
        "usn": usn,
        "name": usn, # Using USN as default name as requested
        "password": "12345", # Default password
        "phone": "0000000000",
        "carbon_score": 0.0,
        "total_items": 0,
        "vouchers": []
    }
    db.users.insert_one(new_user)
    return {"status": "success", "message": "User registered successfully"}

@app.post("/bin/predict-waste")
async def predict_waste(usn: str = Form(...), file: UploadFile = File(...)):
    timestamp = time.time() # Keep as float for precise sorting
    file_path = f"uploads/{usn}_{int(timestamp)}.jpg"
    
    with open(file_path, "wb") as buffer:
        shutil.copyfileobj(file.file, buffer)

    results = model.predict(file_path, conf=0.4)
    detected_items = [model.names[int(c)] for r in results for c in r.boxes.cls]

    # Define what counts as 'Good' waste
    recyclables = ['bottle', 'cup', 'can', 'box'] 
    is_valid = any(item in recyclables for item in detected_items)

    # Log the event immediately for the "Weekly Warning" logic
    db.waste_logs.insert_one({
        "usn": usn,
        "timestamp": timestamp,
        "detected": detected_items if detected_items else ["Unknown Object"],
        "image_path": file_path,
        "is_valid": is_valid,
        "score_impact": 10 if is_valid else 0
    })

    return {
        "status": "success" if is_valid else "warning",
        "usn": usn,
        "detected": detected_items,
        "img_path": file_path
    }
# --- STEP 4: Confirm Disposal & Reward ---
import random
import string

# --- THE RANDOM REWARD ENGINE ---

def generate_reward_code(prefix):
    """Generates a high-security unique 8-character code like XRX-A72B9"""
    suffix = ''.join(random.choices(string.ascii_uppercase + string.digits, k=5))
    return f"{prefix}-{suffix}"

# --- THE RANDOM REWARD ENGINE (REFACTORED) ---
@app.post("/bin/confirm-dispose")
async def confirm_dispose(
    usn: str = Form(...), 
    items: str = Form(...), 
    img_path: str = Form(...),
    dev_override: str = Form(None) # Added for Jury Demo
):
    detected_list = items.split(",")
    points = len(detected_list) * 10 
    
    # 🎰 Reward Selection
    if dev_override and dev_override != "None":
        chosen_reward = dev_override
        print(f"🛠️ DEVELOPER OVERRIDE: Forcing {chosen_reward}")
    else:
        reward_types = ["WiFi", "Xerox", "Canteen"]
        weights = [0.80, 0.15, 0.05]
        chosen_reward = random.choices(reward_types, weights=weights, k=1)[0]
    
    prefixes = {"WiFi": "WFI", "Xerox": "XRX", "Canteen": "CTN"}
    voucher_code = generate_reward_code(prefixes[chosen_reward])
    
    reward_desc = {
        "WiFi": "5-Min Eco-Fi High Speed Tunnel",
        "Xerox": "20% Discount on Photocopying",
        "Canteen": f"₹{random.randint(2, 5)} Instant Cashback"
    }

    # Update User & Save Voucher
    db.users.update_one(
        {"usn": usn},
        {
            "$inc": {"carbon_score": points, "total_items": len(detected_list)},
            "$push": {"vouchers": {
                "code": voucher_code, 
                "reward_type": chosen_reward,
                "description": reward_desc[chosen_reward],
                "status": "unredeemed", 
                "timestamp": time.time()
            }}
        }
    )
    
    return {
        "status": "success", 
        "points": points, 
        "reward_type": chosen_reward, 
        "voucher": voucher_code,
        "description": reward_desc[chosen_reward]
    }

# --- VENDOR VERIFICATION SYSTEM ---

# --- THE VENDOR HANDSHAKE ENGINE ---

@app.get("/verify", response_class=HTMLResponse)
@app.get("/verify/{code}", response_class=HTMLResponse)
async def verify_voucher_terminal(request: Request, code: str = None):
    """
    Forensic Terminal for Xerox/Canteen staff.
    Supports 3-5 Alphanumeric Format (e.g., XRX-YZTXB).
    """
    user_data = None
    voucher_data = None
    status = "idle" # idle, valid, expired, invalid

    if code:
        # Step 1: Query MongoDB for the exact 3-5 formatted code
        user = db.users.find_one({"vouchers.code": code.upper()})
        
        if not user:
            status = "invalid"
        else:
            user_data = user
            # Step 2: Extract the specific voucher details from the user's array
            voucher_data = next((v for v in user['vouchers'] if v['code'] == code.upper()), None)
            status = "expired" if voucher_data['status'] == 'redeemed' else "valid"

    # Step 3: Render the production-grade terminal
    return templates.TemplateResponse("vendor_terminal.html", {
        "request": request,
        "status": status,
        "code": code,
        "user": user_data,
        "voucher": voucher_data
    })

@app.post("/admin/mark-redeemed/{code}")
async def finalize_redemption(code: str):
    """Finalizes the transaction so it can't be reused."""
    redeemed_at = get_ist_now().strftime('%Y-%m-%d %I:%M %p')
    db.users.update_one(
        {"vouchers.code": code},
        {"$set": {
            "vouchers.$.status": "redeemed", 
            "vouchers.$.redeemed_at": redeemed_at
        }}
    )
    return RedirectResponse(url=f"/verify/{code}", status_code=303)

from datetime import datetime
import pytz

# Set IST Timezone
IST = pytz.timezone('Asia/Kolkata')

def get_ist_time():
    return datetime.now(IST).strftime('%Y-%m-%d %I:%M:%S %p')

# --- PROFILE UPDATE ROUTE ---

# --- MANUAL VOUCHER REDEEM ROUTE ---
@app.post("/api/redeem-manual")
async def redeem_manual(usn: str = Form(...), code: str = Form(...)):
    # Find the user and check if the code exists in their unredeemed vouchers
    user = db.users.find_one({"usn": usn})
    
    if not user:
        return {"status": "error", "message": "User not found"}

    # Check if the code is in the user's list
    found = False
    for v in user.get('vouchers', []):
        if v['code'] == code and v['status'] == 'unredeemed':
            found = True
            break
    
    if found:
        # Mark as redeemed with IST timestamp
        db.users.update_one(
            {"usn": usn, "vouchers.code": code},
            {"$set": {
                "vouchers.$.status": "redeemed",
                "vouchers.$.redeemed_at": get_ist_time()
            }}
        )
        return {"status": "success", "message": "Voucher Activated!"}
    
    return {"status": "error", "message": "Invalid or already used code"}

@app.get("/api/hotspots")
async def get_hotspots():
    """Returns the available routers and their hidden passwords"""
    return {
        "ECO_FI_Router_1": "eco_fi_01",
        "ECO_FI_Router_2": "eco_02"
    }




from fastapi import FastAPI, Request, Form, Body, UploadFile, File, HTTPException
from fastapi.templating import Jinja2Templates
from fastapi.staticfiles import StaticFiles
from fastapi.responses import JSONResponse
from datetime import datetime, timedelta
import pytz, time, shutil, random, os
from database import db



# --- HELPER: IST TIMESTAMP ---
def get_ist_now():
    return datetime.now(IST)

# --- 1. STUDENT PROFILE & SECURITY ---
@app.post("/api/update-profile")
async def update_profile(usn: str = Form(...), name: str = Form(...), phone: str = Form(...)):
    db.users.update_one({"usn": usn}, {"$set": {"name": name, "phone": phone}})
    return {"status": "success", "message": "Profile updated successfully"}

@app.post("/api/change-password")
async def change_password(usn: str = Form(...), new_pass: str = Form(...)):
    db.users.update_one({"usn": usn}, {"$set": {"password": new_pass}})
    return {"status": "success", "message": "Security credentials updated"}

# --- 2. ACTIVITY LOGS & LEADERBOARD ---
@app.get("/api/logs/{usn}")
async def get_student_logs(usn: str):
    logs = list(db.waste_logs.find({"usn": usn}).sort("timestamp", -1))
    for log in logs: log["_id"] = str(log["_id"])
    return {"status": "success", "logs": logs}

@app.get("/api/leaderboard")
async def get_leaderboard():
    users = list(db.users.find({}, {"_id": 0, "name": 1, "usn": 1, "carbon_score": 1}).sort("carbon_score", -1).limit(10))
    return users

# --- 3. COMPLAINT SYSTEM ---
@app.post("/api/complaint")
async def file_complaint(usn: str = Form(...), bin_id: str = Form(...), reasons: str = Form(...)):
    complaint = {
        "usn": usn,
        "bin_id": bin_id,
        "reasons": reasons.split(","),
        "status": "open",
        "timestamp": get_ist_now().timestamp()
    }
    db.complaints.insert_one(complaint)
    return {"status": "success", "message": "Complaint filed. Maintenance alerted."}

# --- 4. VOUCHER REDEMPTION (IDEMPOTENT) ---
# Change from Form(...) to Body(...) to match your Flutter app's JSON request
@app.post("/api/redeem-voucher")
async def redeem_voucher(payload: dict = Body(...)):
    usn = payload.get("usn")
    code = payload.get("code")
    
    # Check if voucher exists and is unredeemed
    user = db.users.find_one({
        "usn": usn, 
        "vouchers.code": code, 
        "vouchers.status": "unredeemed"
    })
    
    if not user:
        return {"status": "error", "message": "Invalid or already used voucher"}
    
    redeemed_at = get_ist_now().strftime('%Y-%m-%d %I:%M %p')
    db.users.update_one(
        {"usn": usn, "vouchers.code": code},
        {"$set": {
            "vouchers.$.status": "redeemed", 
            "vouchers.$.redeemed_at": redeemed_at
        }}
    )
    return {"status": "success", "message": "Voucher activated"}

# --- 5. ADMIN DASHBOARD DATA ---
@app.get("/admin/stats")
async def admin_stats():
    return {
        "students": db.users.count_documents({}),
        "bins": db.dustbins.count_documents({}),
        "complaints": db.complaints.count_documents({"status": "open"}),
        "warnings": db.waste_logs.count_documents({"is_valid": False})
    }

@app.get("/manage-complaints", response_class=HTMLResponse)
async def view_complaints(request: Request):
    # Fetch all open complaints
    complaints = list(db.complaints.find().sort("timestamp", -1))
    return templates.TemplateResponse("manage_complaints.html", {"request": request, "complaints": complaints})

@app.post("/admin/resolve-complaint/{complaint_id}")
async def resolve_complaint(complaint_id: str):
    from bson import ObjectId
    db.complaints.update_one({"_id": ObjectId(complaint_id)}, {"$set": {"status": "resolved"}})
    return RedirectResponse(url="/manage-complaints", status_code=303)

# Add this to your main.py for the Admin Dashboard
@app.get("/admin/complaints", response_class=HTMLResponse)
async def view_complaints(request: Request):
    # Retrieve all reports, most recent first
    all_reports = list(db.complaints.find().sort("timestamp", -1))
    return templates.TemplateResponse("complaints_admin.html", {
        "request": request, 
        "reports": all_reports
    })

@app.post("/admin/resolve-complaint/{id}")
async def resolve_complaint(id: str):
    from bson import ObjectId
    # Update status to 'resolved'
    db.complaints.update_one({"_id": ObjectId(id)}, {"$set": {"status": "resolved"}})
    return RedirectResponse(url="/admin/complaints", status_code=303)