from database import db
import random

def inject_test_data():
    if db is None:
        print("Abort: No database connection.")
        return

    # 1. Inject Students (4SN23CG001 to 4SN23CG010)
    students = []
    names = ["Prajwal", "Rahul", "Ananya", "Vikram", "Sneha", "Karthik", "Priya", "Arjun", "Neha", "Sanjay"]
    
    # Clear existing to avoid duplicates during testing
    db.users.delete_many({})
    
    for i in range(1, 11):
        usn = f"4SN23CG{str(i).zfill(3)}"
        students.append({
            "usn": usn,
            "name": names[i-1],
            "password": "12345",
            "phone": f"98765432{i-1}0",
            "carbon_score": round(random.uniform(5.0, 50.0), 2),
            "total_items": random.randint(1, 20),
            "vouchers": []
        })
    
    db.users.insert_many(students)
    print(f"✅ Injected {len(students)} student records.")

    # 2. Inject Dustbins
    db.dustbins.delete_many({})
    dustbins = [
        {"bin_id": "BIN-001", "location": "Main Entrance", "fill_level": 45, "status": "Active"},
        {"bin_id": "BIN-002", "location": "Library Floor 1", "fill_level": 88, "status": "Full"},
        {"bin_id": "BIN-003", "location": "Cafeteria", "fill_level": 12, "status": "Active"},
        {"bin_id": "BIN-004", "location": "CS Dept Lab", "fill_level": 60, "status": "Active"}
    ]
    
    db.dustbins.insert_many(dustbins)
    print(f"✅ Injected {len(dustbins)} dustbin records.")

if __name__ == "__main__":
    inject_test_data()