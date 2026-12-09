import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
import 'dart:math';

void main() {
  runApp(SmartQueueApp());
}

Future<Position> getLocation() async {
  bool serviceEnabled;
  LocationPermission permission;

  serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    return Future.error('Location services are disabled.');
  }

  permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      return Future.error('Permission denied');
    }
  }

  if (permission == LocationPermission.deniedForever) {
    return Future.error('Permission permanently denied');
  }

  return await Geolocator.getCurrentPosition();
}

// ─────────────────────────────────────────────
// Central Data Store for ALL services & cities
// ─────────────────────────────────────────────
class AppData {
  static Map<String, Map<String, List<Map<String, String>>>> serviceData = {
    // ── HOSPITAL ──────────────────────────────
    "Hospital": {
      "Chennai": [
        {"name": "Saveetha Hospital", "distance": "2 km"},
        {"name": "Apollo Chennai", "distance": "3 km"},
        {"name": "MIOT Hospital", "distance": "5 km"},
        {"name": "Global Hospital", "distance": "6 km"},
        {"name": "SRMC Hospital", "distance": "4 km"},
        {"name": "Fortis Chennai", "distance": "7 km"},
        {"name": "Kauvery Hospital", "distance": "3 km"},
        {"name": "Vijaya Hospital", "distance": "5 km"},
        {"name": "SIMS Hospital", "distance": "6 km"},
        {"name": "Billroth Hospital", "distance": "4 km"},
      ],
      "Bangalore": [
        {"name": "Apollo Bangalore", "distance": "3 km"},
        {"name": "Manipal Hospital", "distance": "4 km"},
        {"name": "Fortis Bangalore", "distance": "5 km"},
        {"name": "Narayana Hospital", "distance": "6 km"},
        {"name": "Columbia Asia", "distance": "2 km"},
        {"name": "Sakra Hospital", "distance": "7 km"},
        {"name": "Aster Hospital", "distance": "5 km"},
        {"name": "Rainbow Hospital", "distance": "3 km"},
        {"name": "Cloudnine", "distance": "4 km"},
        {"name": "MS Ramaiah", "distance": "6 km"},
      ],
      "Hyderabad": [
        {"name": "Apollo Hyderabad", "distance": "3 km"},
        {"name": "Yashoda Hospital", "distance": "4 km"},
        {"name": "Care Hospital", "distance": "5 km"},
        {"name": "KIMS Hospital", "distance": "6 km"},
        {"name": "Rainbow Hospital", "distance": "2 km"},
        {"name": "Continental Hospital", "distance": "7 km"},
        {"name": "Sunshine Hospital", "distance": "5 km"},
        {"name": "Medicover Hospital", "distance": "3 km"},
        {"name": "AIG Hospital", "distance": "4 km"},
        {"name": "Global Hospital", "distance": "6 km"},
      ],
      "Mumbai": [
        {"name": "Lilavati Hospital", "distance": "2 km"},
        {"name": "Kokilaben Hospital", "distance": "5 km"},
        {"name": "Hinduja Hospital", "distance": "4 km"},
        {"name": "Nanavati Hospital", "distance": "6 km"},
        {"name": "Fortis Mumbai", "distance": "3 km"},
        {"name": "Jaslok Hospital", "distance": "7 km"},
        {"name": "Wockhardt Hospital", "distance": "5 km"},
        {"name": "Saifee Hospital", "distance": "4 km"},
        {"name": "Global Hospital Mumbai", "distance": "6 km"},
        {"name": "SevenHills Hospital", "distance": "3 km"},
      ],
      "Delhi": [
        {"name": "AIIMS Delhi", "distance": "3 km"},
        {"name": "Max Hospital", "distance": "4 km"},
        {"name": "Fortis Delhi", "distance": "5 km"},
        {"name": "Apollo Delhi", "distance": "6 km"},
        {"name": "BLK Hospital", "distance": "2 km"},
        {"name": "Safdarjung Hospital", "distance": "7 km"},
        {"name": "Medanta Hospital", "distance": "5 km"},
        {"name": "Sir Ganga Ram Hospital", "distance": "4 km"},
        {"name": "Holy Family Hospital", "distance": "6 km"},
        {"name": "Rockland Hospital", "distance": "3 km"},
      ],
      "Kolkata": [
        {"name": "AMRI Hospital", "distance": "2 km"},
        {"name": "Fortis Kolkata", "distance": "5 km"},
        {"name": "Apollo Gleneagles", "distance": "4 km"},
        {"name": "Ruby Hospital", "distance": "6 km"},
        {"name": "Medica Hospital", "distance": "3 km"},
        {"name": "Peerless Hospital", "distance": "7 km"},
        {"name": "Belle Vue Clinic", "distance": "5 km"},
        {"name": "Woodlands Hospital", "distance": "4 km"},
        {"name": "Desun Hospital", "distance": "6 km"},
        {"name": "CMRI Hospital", "distance": "3 km"},
      ],
      "Pune": [
        {"name": "Ruby Hall Clinic", "distance": "3 km"},
        {"name": "Jehangir Hospital", "distance": "4 km"},
        {"name": "Sahyadri Hospital", "distance": "5 km"},
        {"name": "Aditya Birla Hospital", "distance": "6 km"},
        {"name": "Columbia Asia Pune", "distance": "2 km"},
        {"name": "Cloudnine Pune", "distance": "7 km"},
        {"name": "Noble Hospital", "distance": "5 km"},
        {"name": "Deenanath Hospital", "distance": "4 km"},
        {"name": "KEM Hospital Pune", "distance": "6 km"},
        {"name": "Poona Hospital", "distance": "3 km"},
      ],
      "Ahmedabad": [
        {"name": "Zydus Hospital", "distance": "3 km"},
        {"name": "Apollo Ahmedabad", "distance": "5 km"},
        {"name": "Sterling Hospital", "distance": "4 km"},
        {"name": "Shalby Hospital", "distance": "6 km"},
        {"name": "SAL Hospital", "distance": "2 km"},
        {"name": "CIMS Hospital", "distance": "7 km"},
        {"name": "HCG Hospital", "distance": "5 km"},
        {"name": "Medilink Hospital", "distance": "4 km"},
        {"name": "Bodyline Hospital", "distance": "6 km"},
        {"name": "KD Hospital", "distance": "3 km"},
      ],
      "Jaipur": [
        {"name": "Fortis Jaipur", "distance": "2 km"},
        {"name": "SMS Hospital", "distance": "4 km"},
        {"name": "EHCC Hospital", "distance": "5 km"},
        {"name": "Narayana Jaipur", "distance": "6 km"},
        {"name": "Apex Hospital", "distance": "3 km"},
        {"name": "Santokba Hospital", "distance": "7 km"},
        {"name": "Shalby Jaipur", "distance": "5 km"},
        {"name": "Metro Hospital", "distance": "4 km"},
        {"name": "Rukmani Hospital", "distance": "6 km"},
        {"name": "Tagore Hospital", "distance": "3 km"},
      ],
      "Coimbatore": [
        {"name": "KMCH Hospital", "distance": "3 km"},
        {"name": "PSG Hospital", "distance": "4 km"},
        {"name": "Ganga Hospital", "distance": "5 km"},
        {"name": "Kovai Medical Center", "distance": "6 km"},
        {"name": "Royal Care Hospital", "distance": "2 km"},
        {"name": "Sri Ramakrishna Hospital", "distance": "7 km"},
        {"name": "Aravind Eye Hospital", "distance": "5 km"},
        {"name": "KG Hospital", "distance": "4 km"},
        {"name": "Lotus Eye Hospital", "distance": "6 km"},
        {"name": "VGM Hospital", "distance": "3 km"},
      ],
    },

    // ── TEMPLE ────────────────────────────────
    "Temple": {
      "Chennai": [
        {"name": "Kapaleeshwarar Temple", "distance": "2 km"},
        {"name": "Parthasarathy Temple", "distance": "4 km"},
        {"name": "Vadapalani Murugan Temple", "distance": "5 km"},
        {"name": "Arulmigu Mundakakanni Amman Temple", "distance": "6 km"},
        {"name": "Sri Ashtalakshmi Temple", "distance": "7 km"},
        {"name": "Marundeeswarar Temple", "distance": "3 km"},
        {"name": "Chitrakulam Vinayagar Temple", "distance": "4 km"},
        {"name": "Sri Kanchi Kamakshi Temple", "distance": "5 km"},
        {"name": "Tiruvottiyur Thyagaraja Temple", "distance": "8 km"},
        {"name": "Sri Veeraraghava Swamy Temple", "distance": "6 km"},
      ],
      "Bangalore": [
        {"name": "ISKCON Bangalore", "distance": "3 km"},
        {"name": "Bull Temple (Nandi Temple)", "distance": "4 km"},
        {"name": "Gavi Gangadhareshwara Temple", "distance": "5 km"},
        {"name": "Dodda Ganesha Temple", "distance": "2 km"},
        {"name": "Halasuru Someshwara Temple", "distance": "6 km"},
        {"name": "Banashankari Temple", "distance": "7 km"},
        {"name": "Ulsoor Lake Someshwara Temple", "distance": "4 km"},
        {"name": "Kote Venkataramana Temple", "distance": "5 km"},
        {"name": "Chokkanathaswamy Temple", "distance": "6 km"},
        {"name": "Sri Lakshmi Venkateshwara Temple", "distance": "3 km"},
      ],
      "Hyderabad": [
        {"name": "Birla Mandir", "distance": "2 km"},
        {"name": "Chilkur Balaji Temple", "distance": "8 km"},
        {"name": "Keesaragutta Temple", "distance": "10 km"},
        {"name": "Sri Jagannath Temple", "distance": "4 km"},
        {"name": "Sanghi Temple", "distance": "12 km"},
        {"name": "Sri Sita Ramachandra Swamy Temple", "distance": "6 km"},
        {"name": "Akkanna Madanna Temple", "distance": "3 km"},
        {"name": "Sri Venkateswara Swamy Temple", "distance": "5 km"},
        {"name": "Anantha Padmanabha Swamy Temple", "distance": "7 km"},
        {"name": "Sri Ramalingeswara Swamy Temple", "distance": "9 km"},
      ],
      "Mumbai": [
        {"name": "Siddhivinayak Temple", "distance": "3 km"},
        {"name": "Mahalaxmi Temple", "distance": "4 km"},
        {"name": "Babulnath Temple", "distance": "5 km"},
        {"name": "Mumbadevi Temple", "distance": "6 km"},
        {"name": "Walkeshwar Temple", "distance": "7 km"},
        {"name": "ISKCON Mumbai (Juhu)", "distance": "8 km"},
        {"name": "Sri Swaminarayan Mandir", "distance": "5 km"},
        {"name": "Banganga Tank Temple", "distance": "6 km"},
        {"name": "Shree Mahalaxmi Mandir", "distance": "4 km"},
        {"name": "Vithoba Temple", "distance": "3 km"},
      ],
      "Delhi": [
        {"name": "Akshardham Temple", "distance": "5 km"},
        {"name": "Lotus Temple", "distance": "6 km"},
        {"name": "Birla Mandir (Laxminarayan)", "distance": "4 km"},
        {"name": "Chattarpur Temple", "distance": "8 km"},
        {"name": "ISKCON Delhi", "distance": "7 km"},
        {"name": "Chhattarpur Mandir", "distance": "9 km"},
        {"name": "Yogmaya Temple", "distance": "3 km"},
        {"name": "Kalkaji Temple", "distance": "5 km"},
        {"name": "Hanuman Temple (CP)", "distance": "2 km"},
        {"name": "Shri Adya Katyayani Shakti Peeth", "distance": "10 km"},
      ],
      "Kolkata": [
        {"name": "Dakshineswar Kali Temple", "distance": "8 km"},
        {"name": "Kalighat Temple", "distance": "3 km"},
        {"name": "Belur Math", "distance": "9 km"},
        {"name": "Birla Mandir Kolkata", "distance": "4 km"},
        {"name": "Tarakeshwar Temple", "distance": "12 km"},
        {"name": "Adyapeath Temple", "distance": "7 km"},
        {"name": "Thanthania Kali Temple", "distance": "2 km"},
        {"name": "Pareshnath Jain Temple", "distance": "5 km"},
        {"name": "Chintamani Durgabari", "distance": "6 km"},
        {"name": "Sri Ramakrishna Temple", "distance": "10 km"},
      ],
      "Pune": [
        {"name": "Dagdusheth Halwai Ganapati", "distance": "2 km"},
        {"name": "Parvati Hill Temple", "distance": "3 km"},
        {"name": "Kasba Ganesh Temple", "distance": "2 km"},
        {"name": "ISKCON Pune", "distance": "5 km"},
        {"name": "Omkareshwar Temple", "distance": "4 km"},
        {"name": "Tambdi Jogeshwari Temple", "distance": "6 km"},
        {"name": "Shreemant Dagdusheth Temple", "distance": "3 km"},
        {"name": "Chaturshringi Temple", "distance": "5 km"},
        {"name": "Pashan Devi Temple", "distance": "7 km"},
        {"name": "Shaniwar Wada Shiva Temple", "distance": "4 km"},
      ],
      "Ahmedabad": [
        {"name": "Akshardham (Gandhinagar)", "distance": "8 km"},
        {"name": "Swaminarayan Mandir", "distance": "3 km"},
        {"name": "Hutheesing Jain Temple", "distance": "4 km"},
        {"name": "Kankaria Hathikhana Temple", "distance": "5 km"},
        {"name": "Jagannath Temple Ahmedabad", "distance": "2 km"},
        {"name": "Shankheshwar Parshwanath Temple", "distance": "6 km"},
        {"name": "ISKCON Ahmedabad", "distance": "7 km"},
        {"name": "Bhid Bhanjan Ganesh Temple", "distance": "4 km"},
        {"name": "Shri Navghan Mahavir Temple", "distance": "5 km"},
        {"name": "Kalika Mata Temple", "distance": "6 km"},
      ],
      "Jaipur": [
        {"name": "Govind Dev Ji Temple", "distance": "2 km"},
        {"name": "Birla Mandir Jaipur", "distance": "3 km"},
        {"name": "Galtaji (Monkey Temple)", "distance": "5 km"},
        {"name": "Moti Doongri Ganesh Temple", "distance": "4 km"},
        {"name": "Jagat Shiromani Temple", "distance": "6 km"},
        {"name": "Khole Ke Hanuman Ji Temple", "distance": "5 km"},
        {"name": "Sisodia Rani Ka Bagh Temple", "distance": "7 km"},
        {"name": "Shila Devi Temple", "distance": "8 km"},
        {"name": "Laxmi Narayan Temple", "distance": "3 km"},
        {"name": "Saraswati Temple Jaipur", "distance": "4 km"},
      ],
      "Coimbatore": [
        {"name": "Marudamalai Murugan Temple", "distance": "5 km"},
        {"name": "Arulmigu Eachanari Vinayagar Temple", "distance": "4 km"},
        {"name": "Patanjali Yoga Centre Temple", "distance": "6 km"},
        {"name": "Perur Pateeswarar Temple", "distance": "3 km"},
        {"name": "Siruvani Murugan Temple", "distance": "8 km"},
        {"name": "Koniamman Temple", "distance": "2 km"},
        {"name": "Sangameswarar Temple", "distance": "5 km"},
        {"name": "Arulmigu Nanjundeshwarar Temple", "distance": "6 km"},
        {"name": "Sri Ayyappa Temple Coimbatore", "distance": "4 km"},
        {"name": "Arulmigu Subramaniya Swamy Temple", "distance": "7 km"},
      ],
    },

    // ── GOVERNMENT OFFICE ──────────────────────
    "Government Office": {
      "Chennai": [
        {"name": "Chennai Collectorate", "distance": "3 km"},
        {"name": "Regional Passport Office", "distance": "5 km"},
        {"name": "Tamil Nadu Secretariat", "distance": "4 km"},
        {"name": "Chennai Corporation HQ", "distance": "3 km"},
        {"name": "Sub-Registrar Office (Nungambakkam)", "distance": "4 km"},
        {"name": "RTO Chennai Central", "distance": "6 km"},
        {"name": "TNPSC Office", "distance": "5 km"},
        {"name": "District Employment Office", "distance": "4 km"},
        {"name": "Income Tax Office Chennai", "distance": "3 km"},
        {"name": "GHMC Service Centre", "distance": "5 km"},
      ],
      "Bangalore": [
        {"name": "Bruhat Bengaluru Mahanagara Palike", "distance": "3 km"},
        {"name": "Regional Passport Office Bangalore", "distance": "5 km"},
        {"name": "DC Office Bangalore Urban", "distance": "4 km"},
        {"name": "RTO Bangalore East", "distance": "6 km"},
        {"name": "Karnataka Secretariat", "distance": "3 km"},
        {"name": "BESCOM Consumer Centre", "distance": "4 km"},
        {"name": "Taluk Office Bangalore", "distance": "5 km"},
        {"name": "Income Tax Office Bangalore", "distance": "4 km"},
        {"name": "BMRCL Office", "distance": "3 km"},
        {"name": "District Court Bangalore", "distance": "6 km"},
      ],
      "Hyderabad": [
        {"name": "GHMC Head Office", "distance": "3 km"},
        {"name": "Passport Seva Kendra Hyderabad", "distance": "5 km"},
        {"name": "Collectorate Hyderabad", "distance": "4 km"},
        {"name": "RTO Hyderabad West", "distance": "6 km"},
        {"name": "Telangana Secretariat", "distance": "3 km"},
        {"name": "HMWSSB Office", "distance": "4 km"},
        {"name": "Income Tax Office Hyderabad", "distance": "5 km"},
        {"name": "Taluk Office Secunderabad", "distance": "4 km"},
        {"name": "District Court Hyderabad", "distance": "3 km"},
        {"name": "Municipal Court Hyderabad", "distance": "5 km"},
      ],
      "Mumbai": [
        {"name": "Mantralaya Mumbai", "distance": "4 km"},
        {"name": "Regional Passport Office Mumbai", "distance": "5 km"},
        {"name": "BMC HQ", "distance": "3 km"},
        {"name": "RTO Mumbai Central", "distance": "5 km"},
        {"name": "District Collectorate Mumbai", "distance": "4 km"},
        {"name": "Income Tax Office Mumbai", "distance": "3 km"},
        {"name": "Talati Office Bandra", "distance": "5 km"},
        {"name": "Sub-Registrar Office Andheri", "distance": "6 km"},
        {"name": "Mumbai High Court", "distance": "4 km"},
        {"name": "Employment Office Mumbai", "distance": "5 km"},
      ],
      "Delhi": [
        {"name": "Delhi Secretariat", "distance": "4 km"},
        {"name": "Regional Passport Office Delhi", "distance": "5 km"},
        {"name": "MCD HQ", "distance": "3 km"},
        {"name": "RTO Delhi East", "distance": "5 km"},
        {"name": "District Collectorate South Delhi", "distance": "4 km"},
        {"name": "Income Tax Office Delhi", "distance": "3 km"},
        {"name": "SDM Office Karol Bagh", "distance": "4 km"},
        {"name": "Delhi High Court", "distance": "5 km"},
        {"name": "Sub-Registrar Office CP", "distance": "4 km"},
        {"name": "Employment Office Delhi", "distance": "5 km"},
      ],
      "Kolkata": [
        {"name": "West Bengal Secretariat (Nabanna)", "distance": "6 km"},
        {"name": "Regional Passport Office Kolkata", "distance": "5 km"},
        {"name": "KMC HQ", "distance": "3 km"},
        {"name": "RTO Kolkata", "distance": "4 km"},
        {"name": "District Collectorate Kolkata", "distance": "4 km"},
        {"name": "Income Tax Office Kolkata", "distance": "3 km"},
        {"name": "Sub-Registrar Office Salt Lake", "distance": "6 km"},
        {"name": "Calcutta High Court", "distance": "4 km"},
        {"name": "BDO Office Kolkata", "distance": "5 km"},
        {"name": "Employment Office Kolkata", "distance": "4 km"},
      ],
      "Pune": [
        {"name": "Pune Collectorate", "distance": "3 km"},
        {"name": "Regional Passport Office Pune", "distance": "5 km"},
        {"name": "PMC HQ", "distance": "3 km"},
        {"name": "RTO Pune", "distance": "5 km"},
        {"name": "Sub-Registrar Office Shivajinagar", "distance": "4 km"},
        {"name": "Income Tax Office Pune", "distance": "4 km"},
        {"name": "Talathi Office Hadapsar", "distance": "6 km"},
        {"name": "District Court Pune", "distance": "3 km"},
        {"name": "MSEB Office Pune", "distance": "5 km"},
        {"name": "Employment Office Pune", "distance": "4 km"},
      ],
      "Ahmedabad": [
        {"name": "Ahmedabad Collectorate", "distance": "4 km"},
        {"name": "Regional Passport Office Ahmedabad", "distance": "5 km"},
        {"name": "AMC HQ", "distance": "3 km"},
        {"name": "RTO Ahmedabad", "distance": "5 km"},
        {"name": "Sub-Registrar Office Navrangpura", "distance": "4 km"},
        {"name": "Income Tax Office Ahmedabad", "distance": "3 km"},
        {"name": "Talati Office Satellite", "distance": "5 km"},
        {"name": "Gujarat High Court", "distance": "4 km"},
        {"name": "DGVCL Office", "distance": "5 km"},
        {"name": "Employment Office Ahmedabad", "distance": "4 km"},
      ],
      "Jaipur": [
        {"name": "Jaipur Collectorate", "distance": "3 km"},
        {"name": "Regional Passport Office Jaipur", "distance": "5 km"},
        {"name": "JMC HQ", "distance": "3 km"},
        {"name": "RTO Jaipur", "distance": "5 km"},
        {"name": "Sub-Registrar Office Jaipur", "distance": "4 km"},
        {"name": "Income Tax Office Jaipur", "distance": "4 km"},
        {"name": "SDM Office Civil Lines", "distance": "3 km"},
        {"name": "Rajasthan High Court", "distance": "5 km"},
        {"name": "JVVNL Office", "distance": "4 km"},
        {"name": "Employment Office Jaipur", "distance": "5 km"},
      ],
      "Coimbatore": [
        {"name": "Coimbatore Collectorate", "distance": "3 km"},
        {"name": "Passport Seva Kendra Coimbatore", "distance": "4 km"},
        {"name": "Coimbatore Corporation HQ", "distance": "3 km"},
        {"name": "RTO Coimbatore", "distance": "5 km"},
        {"name": "Sub-Registrar Office RS Puram", "distance": "4 km"},
        {"name": "Income Tax Office Coimbatore", "distance": "4 km"},
        {"name": "TANGEDCO Office", "distance": "5 km"},
        {"name": "District Court Coimbatore", "distance": "3 km"},
        {"name": "Taluk Office Coimbatore", "distance": "4 km"},
        {"name": "Employment Office Coimbatore", "distance": "5 km"},
      ],
    },

    // ── RESTAURANT ────────────────────────────
    "Restaurant": {
      "Chennai": [
        {"name": "Saravana Bhavan", "distance": "1 km"},
        {"name": "Murugan Idli Shop", "distance": "2 km"},
        {"name": "Anjappar Chettinad", "distance": "3 km"},
        {"name": "Buhari Hotel", "distance": "4 km"},
        {"name": "Hotel Palmgrove", "distance": "5 km"},
        {"name": "Grill On The Terrace", "distance": "3 km"},
        {"name": "Junior Kuppanna", "distance": "4 km"},
        {"name": "Tuscana Pizzeria", "distance": "5 km"},
        {"name": "The Flying Elephant", "distance": "6 km"},
        {"name": "Pind Balluchi", "distance": "4 km"},
      ],
      "Bangalore": [
        {"name": "MTR (Mavalli Tiffin Rooms)", "distance": "2 km"},
        {"name": "CTR Shree Sagar", "distance": "3 km"},
        {"name": "Vidyarthi Bhavan", "distance": "4 km"},
        {"name": "Toit Brewpub", "distance": "5 km"},
        {"name": "Koshy's Restaurant", "distance": "3 km"},
        {"name": "Brahmin's Coffee Bar", "distance": "2 km"},
        {"name": "The Fatty Bao", "distance": "4 km"},
        {"name": "Sunny's", "distance": "5 km"},
        {"name": "Empire Restaurant", "distance": "3 km"},
        {"name": "Karavalli", "distance": "6 km"},
      ],
      "Hyderabad": [
        {"name": "Paradise Biryani", "distance": "2 km"},
        {"name": "Bawarchi Restaurant", "distance": "3 km"},
        {"name": "Shah Ghouse Cafe", "distance": "4 km"},
        {"name": "Chutneys", "distance": "3 km"},
        {"name": "Rayalaseema Ruchulu", "distance": "5 km"},
        {"name": "Hotel Nayaab", "distance": "4 km"},
        {"name": "Govind Dham", "distance": "3 km"},
        {"name": "Pista House", "distance": "2 km"},
        {"name": "Ohri's Dum Pukht Jolly Nabobs", "distance": "5 km"},
        {"name": "Southern Spice", "distance": "4 km"},
      ],
      "Mumbai": [
        {"name": "Trishna", "distance": "3 km"},
        {"name": "Britannia & Co.", "distance": "4 km"},
        {"name": "Cafe Mondegar", "distance": "3 km"},
        {"name": "Leopold Cafe", "distance": "3 km"},
        {"name": "Khyber Restaurant", "distance": "4 km"},
        {"name": "Mahesh Lunch Home", "distance": "5 km"},
        {"name": "Gajalee", "distance": "4 km"},
        {"name": "Revival Restaurant", "distance": "3 km"},
        {"name": "Swati Snacks", "distance": "4 km"},
        {"name": "Cream Centre", "distance": "5 km"},
      ],
      "Delhi": [
        {"name": "Bukhara (ITC Maurya)", "distance": "5 km"},
        {"name": "Karim's Jama Masjid", "distance": "3 km"},
        {"name": "Saravana Bhavan Delhi", "distance": "4 km"},
        {"name": "Indian Accent", "distance": "6 km"},
        {"name": "Gulati Restaurant", "distance": "4 km"},
        {"name": "Moti Mahal Delux", "distance": "5 km"},
        {"name": "Nathu's Sweets", "distance": "3 km"},
        {"name": "Dum Pukht", "distance": "6 km"},
        {"name": "Paranthe Wali Gali", "distance": "4 km"},
        {"name": "Lodi - The Garden Restaurant", "distance": "5 km"},
      ],
      "Kolkata": [
        {"name": "Peter Cat", "distance": "3 km"},
        {"name": "Arsalan", "distance": "4 km"},
        {"name": "Trincas", "distance": "3 km"},
        {"name": "Oh Calcutta!", "distance": "4 km"},
        {"name": "Mocambo", "distance": "3 km"},
        {"name": "6 Ballygunge Place", "distance": "5 km"},
        {"name": "Kewpie's Kitchen", "distance": "4 km"},
        {"name": "Flurys", "distance": "2 km"},
        {"name": "Bhojohori Manna", "distance": "4 km"},
        {"name": "Aminia", "distance": "5 km"},
      ],
      "Pune": [
        {"name": "Vaishali Restaurant", "distance": "2 km"},
        {"name": "Shreyas Restaurant", "distance": "3 km"},
        {"name": "The Pune Cantonment Cafe", "distance": "4 km"},
        {"name": "Malaka Spice", "distance": "4 km"},
        {"name": "Kawwali", "distance": "5 km"},
        {"name": "Cafe Peter", "distance": "3 km"},
        {"name": "Hotel Roopali", "distance": "2 km"},
        {"name": "Sujata Mastani", "distance": "3 km"},
        {"name": "Savya Rasa", "distance": "5 km"},
        {"name": "Dario's", "distance": "4 km"},
      ],
      "Ahmedabad": [
        {"name": "Agashiye (House of MG)", "distance": "3 km"},
        {"name": "Vishalla", "distance": "5 km"},
        {"name": "Gordhan Thal", "distance": "4 km"},
        {"name": "Green House", "distance": "3 km"},
        {"name": "Rajwadu", "distance": "6 km"},
        {"name": "Honest Restaurant", "distance": "4 km"},
        {"name": "Mirch Masala", "distance": "3 km"},
        {"name": "Swati Snacks Ahmedabad", "distance": "4 km"},
        {"name": "Local Chakna", "distance": "5 km"},
        {"name": "Cafe Patang", "distance": "4 km"},
      ],
      "Jaipur": [
        {"name": "Suvarna Mahal (Rambagh Palace)", "distance": "5 km"},
        {"name": "Laxmi Misthan Bhandar (LMB)", "distance": "3 km"},
        {"name": "Niros Restaurant", "distance": "3 km"},
        {"name": "Peacock Rooftop Restaurant", "distance": "4 km"},
        {"name": "Chokhi Dhani", "distance": "8 km"},
        {"name": "Steam Restaurant", "distance": "4 km"},
        {"name": "Handi Restaurant", "distance": "3 km"},
        {"name": "Copper Chimney Jaipur", "distance": "4 km"},
        {"name": "Anokhi Cafe", "distance": "5 km"},
        {"name": "Four Seasons Restaurant", "distance": "3 km"},
      ],
      "Coimbatore": [
        {"name": "Sree Annapoorna", "distance": "2 km"},
        {"name": "Selvam Restaurant", "distance": "3 km"},
        {"name": "Hotel Tamil Nadu", "distance": "4 km"},
        {"name": "Shree Annapoorna Sree Gowrishankar", "distance": "3 km"},
        {"name": "RRR Restaurant", "distance": "4 km"},
        {"name": "Sri Murugan Idli Shop", "distance": "2 km"},
        {"name": "Dhaabba Express", "distance": "3 km"},
        {"name": "The Pumkin Patch Cafe", "distance": "5 km"},
        {"name": "Cafe Arabica", "distance": "4 km"},
        {"name": "Malabar Palace Coimbatore", "distance": "5 km"},
      ],
    },

    // ── COLLEGE OFFICE ────────────────────────
    "College Office": {
      "Chennai": [
        {"name": "Anna University Admin Office", "distance": "5 km"},
        {"name": "IIT Madras Admin Block", "distance": "6 km"},
        {"name": "Loyola College Office", "distance": "4 km"},
        {"name": "Madras Christian College Office", "distance": "5 km"},
        {"name": "Presidency College Office", "distance": "3 km"},
        {"name": "Saveetha Engineering College", "distance": "7 km"},
        {"name": "SRM University Admin Office", "distance": "8 km"},
        {"name": "VIT Chennai Admin", "distance": "6 km"},
        {"name": "Vels University Admin", "distance": "5 km"},
        {"name": "SSN College Office", "distance": "7 km"},
      ],
      "Bangalore": [
        {"name": "IISc Admin Office", "distance": "4 km"},
        {"name": "Bangalore University Admin", "distance": "5 km"},
        {"name": "Christ University Admin", "distance": "3 km"},
        {"name": "RV College Admin", "distance": "5 km"},
        {"name": "PES University Admin", "distance": "4 km"},
        {"name": "BMS College Admin", "distance": "5 km"},
        {"name": "Reva University Admin", "distance": "7 km"},
        {"name": "Dayananda Sagar College Admin", "distance": "5 km"},
        {"name": "Jain University Admin", "distance": "4 km"},
        {"name": "NMAM Nitte Bangalore Admin", "distance": "6 km"},
      ],
      "Hyderabad": [
        {"name": "University of Hyderabad Admin", "distance": "6 km"},
        {"name": "JNTUH Admin Office", "distance": "5 km"},
        {"name": "Osmania University Admin", "distance": "4 km"},
        {"name": "BITS Pilani Hyderabad Admin", "distance": "8 km"},
        {"name": "IIIT Hyderabad Admin", "distance": "6 km"},
        {"name": "Nalsar University Admin", "distance": "5 km"},
        {"name": "ICFAI University Admin", "distance": "4 km"},
        {"name": "Mahindra University Admin", "distance": "7 km"},
        {"name": "CMR Engineering College Admin", "distance": "5 km"},
        {"name": "Vasavi College Admin", "distance": "4 km"},
      ],
      "Mumbai": [
        {"name": "University of Mumbai Admin", "distance": "4 km"},
        {"name": "IIT Bombay Admin Office", "distance": "7 km"},
        {"name": "TISS Admin Office", "distance": "5 km"},
        {"name": "Mithibai College Admin", "distance": "4 km"},
        {"name": "Wilson College Admin", "distance": "3 km"},
        {"name": "St. Xavier's College Admin", "distance": "4 km"},
        {"name": "Jai Hind College Admin", "distance": "3 km"},
        {"name": "NMIMS Admin Office", "distance": "5 km"},
        {"name": "VJTI Admin Office", "distance": "4 km"},
        {"name": "SP Jain Admin Office", "distance": "5 km"},
      ],
      "Delhi": [
        {"name": "Delhi University North Campus", "distance": "5 km"},
        {"name": "JNU Admin Office", "distance": "7 km"},
        {"name": "IIT Delhi Admin", "distance": "6 km"},
        {"name": "St. Stephens College Admin", "distance": "5 km"},
        {"name": "Miranda House Admin", "distance": "5 km"},
        {"name": "Hindu College Admin", "distance": "5 km"},
        {"name": "Jamia Millia Islamia Admin", "distance": "6 km"},
        {"name": "Ambedkar University Admin", "distance": "4 km"},
        {"name": "IGNOU Admin Office", "distance": "8 km"},
        {"name": "Sri Ram College Admin", "distance": "5 km"},
      ],
      "Kolkata": [
        {"name": "Calcutta University Admin", "distance": "3 km"},
        {"name": "Jadavpur University Admin", "distance": "5 km"},
        {"name": "Presidency University Admin", "distance": "4 km"},
        {"name": "IIT Kharagpur Admin (Kolkata Office)", "distance": "6 km"},
        {"name": "IIM Calcutta Admin", "distance": "7 km"},
        {"name": "St. Xavier's Kolkata Admin", "distance": "3 km"},
        {"name": "Scottish Church College Admin", "distance": "4 km"},
        {"name": "Bethune College Admin", "distance": "4 km"},
        {"name": "Sister Nivedita University Admin", "distance": "6 km"},
        {"name": "NSHM Knowledge Campus", "distance": "5 km"},
      ],
      "Pune": [
        {"name": "Savitribai Phule Pune University", "distance": "4 km"},
        {"name": "Symbiosis International Admin", "distance": "5 km"},
        {"name": "Fergusson College Admin", "distance": "3 km"},
        {"name": "MIT Pune Admin Office", "distance": "5 km"},
        {"name": "Bharati Vidyapeeth Admin", "distance": "4 km"},
        {"name": "COEP Admin Office", "distance": "3 km"},
        {"name": "Indira College Admin", "distance": "6 km"},
        {"name": "Modern College Admin", "distance": "4 km"},
        {"name": "VIT Pune Admin", "distance": "5 km"},
        {"name": "SIBM Admin Office", "distance": "4 km"},
      ],
      "Ahmedabad": [
        {"name": "Gujarat University Admin", "distance": "4 km"},
        {"name": "IIM Ahmedabad Admin", "distance": "5 km"},
        {"name": "NID Ahmedabad Admin", "distance": "4 km"},
        {"name": "CEPT University Admin", "distance": "4 km"},
        {"name": "Nirma University Admin", "distance": "6 km"},
        {"name": "GLS University Admin", "distance": "3 km"},
        {"name": "LD Arts College Admin", "distance": "4 km"},
        {"name": "Ahmedabad University Admin", "distance": "5 km"},
        {"name": "PDPU Admin Office", "distance": "7 km"},
        {"name": "DAIICT Admin Office", "distance": "6 km"},
      ],
      "Jaipur": [
        {"name": "University of Rajasthan Admin", "distance": "4 km"},
        {"name": "Malaviya NIT Admin", "distance": "5 km"},
        {"name": "BITS Pilani Jaipur Admin", "distance": "6 km"},
        {"name": "JECRC University Admin", "distance": "7 km"},
        {"name": "Poornima University Admin", "distance": "6 km"},
        {"name": "Amity University Jaipur Admin", "distance": "8 km"},
        {"name": "LNM Institute Admin", "distance": "5 km"},
        {"name": "Manipal University Jaipur Admin", "distance": "7 km"},
        {"name": "Government College Jaipur Admin", "distance": "4 km"},
        {"name": "IIS University Admin", "distance": "5 km"},
      ],
      "Coimbatore": [
        {"name": "PSG College Admin", "distance": "3 km"},
        {
          "name": "Coimbatore Institute of Technology Admin",
          "distance": "4 km",
        },
        {"name": "Sri Krishna College Admin", "distance": "4 km"},
        {"name": "KIOT Admin Office", "distance": "5 km"},
        {"name": "Amrita Coimbatore Admin", "distance": "6 km"},
        {"name": "KPR Institute Admin", "distance": "7 km"},
        {"name": "Nirmala College Admin", "distance": "3 km"},
        {"name": "Dr.NGP Institute Admin", "distance": "5 km"},
        {"name": "Sri Eshwar College Admin", "distance": "4 km"},
        {"name": "Rathinam College Admin", "distance": "5 km"},
      ],
    },

    // ── BUS PASS CENTER ───────────────────────
    "Bus Pass Center": {
      "Chennai": [
        {"name": "CMBT Bus Pass Counter", "distance": "2 km"},
        {"name": "MTC Pass Centre Koyambedu", "distance": "3 km"},
        {"name": "MTC Pass Centre Tambaram", "distance": "6 km"},
        {"name": "MTC Pass Centre Perambur", "distance": "5 km"},
        {"name": "MTC Pass Centre Anna Nagar", "distance": "4 km"},
        {"name": "MTC Pass Centre T. Nagar", "distance": "3 km"},
        {"name": "MTC Pass Centre Vadapalani", "distance": "4 km"},
        {"name": "MTC Pass Centre Adyar", "distance": "5 km"},
        {"name": "MTC Pass Centre Guindy", "distance": "4 km"},
        {"name": "MTC Pass Centre Velachery", "distance": "5 km"},
      ],
      "Bangalore": [
        {"name": "BMTC Pass Centre Majestic", "distance": "3 km"},
        {"name": "BMTC Pass Centre Shivajinagar", "distance": "4 km"},
        {"name": "BMTC Pass Centre Silk Board", "distance": "6 km"},
        {"name": "BMTC Pass Centre Banashankari", "distance": "5 km"},
        {"name": "BMTC Pass Centre Yeshwantpur", "distance": "5 km"},
        {"name": "BMTC Pass Centre Koramangala", "distance": "4 km"},
        {"name": "BMTC Pass Centre Whitefield", "distance": "8 km"},
        {"name": "BMTC Pass Centre Electronic City", "distance": "7 km"},
        {"name": "BMTC Pass Centre Hebbal", "distance": "6 km"},
        {"name": "BMTC Pass Centre JP Nagar", "distance": "5 km"},
      ],
      "Hyderabad": [
        {"name": "TSRTC Pass Centre Jubilee Bus Stand", "distance": "3 km"},
        {
          "name": "TSRTC Pass Centre Mahatma Gandhi Bus Stand",
          "distance": "4 km",
        },
        {"name": "TSRTC Pass Centre Secunderabad", "distance": "5 km"},
        {"name": "TSRTC Pass Centre Kukatpally", "distance": "6 km"},
        {"name": "TSRTC Pass Centre Dilsukhnagar", "distance": "4 km"},
        {"name": "TSRTC Pass Centre LB Nagar", "distance": "5 km"},
        {"name": "TSRTC Pass Centre Uppal", "distance": "7 km"},
        {"name": "TSRTC Pass Centre Mehdipatnam", "distance": "4 km"},
        {"name": "TSRTC Pass Centre Begumpet", "distance": "3 km"},
        {"name": "TSRTC Pass Centre Ameerpet", "distance": "4 km"},
      ],
      "Mumbai": [
        {"name": "BEST Bus Pass Centre Colaba", "distance": "3 km"},
        {"name": "BEST Pass Centre Bandra", "distance": "4 km"},
        {"name": "BEST Pass Centre Andheri", "distance": "5 km"},
        {"name": "BEST Pass Centre Borivali", "distance": "7 km"},
        {"name": "BEST Pass Centre Dadar", "distance": "4 km"},
        {"name": "BEST Pass Centre Kurla", "distance": "5 km"},
        {"name": "BEST Pass Centre Ghatkopar", "distance": "6 km"},
        {"name": "BEST Pass Centre Mulund", "distance": "7 km"},
        {"name": "BEST Pass Centre Thane", "distance": "8 km"},
        {"name": "BEST Pass Centre Worli", "distance": "4 km"},
      ],
      "Delhi": [
        {"name": "DTC Pass Centre ISBT Kashmere Gate", "distance": "5 km"},
        {"name": "DTC Pass Centre Sarai Kale Khan", "distance": "5 km"},
        {"name": "DTC Pass Centre Anand Vihar", "distance": "6 km"},
        {"name": "DTC Pass Centre Dhaula Kuan", "distance": "4 km"},
        {"name": "DTC Pass Centre Nehru Place", "distance": "5 km"},
        {"name": "DTC Pass Centre Uttam Nagar", "distance": "6 km"},
        {"name": "DTC Pass Centre Laxmi Nagar", "distance": "5 km"},
        {"name": "DTC Pass Centre Rohini", "distance": "7 km"},
        {"name": "DTC Pass Centre Dwarka", "distance": "8 km"},
        {"name": "DTC Pass Centre Saket", "distance": "5 km"},
      ],
      "Kolkata": [
        {"name": "WBTC Pass Centre Esplanade", "distance": "3 km"},
        {"name": "WBTC Pass Centre Howrah", "distance": "4 km"},
        {"name": "WBTC Pass Centre Ultadanga", "distance": "5 km"},
        {"name": "WBTC Pass Centre Gariahat", "distance": "4 km"},
        {"name": "WBTC Pass Centre Tollygunge", "distance": "5 km"},
        {"name": "WBTC Pass Centre Shyambazar", "distance": "4 km"},
        {"name": "WBTC Pass Centre Salt Lake", "distance": "6 km"},
        {"name": "WBTC Pass Centre New Market", "distance": "3 km"},
        {"name": "WBTC Pass Centre Behala", "distance": "6 km"},
        {"name": "WBTC Pass Centre Barasat", "distance": "8 km"},
      ],
      "Pune": [
        {"name": "PMPML Pass Centre Swargate", "distance": "3 km"},
        {"name": "PMPML Pass Centre Shivajinagar", "distance": "4 km"},
        {"name": "PMPML Pass Centre Kothrud", "distance": "4 km"},
        {"name": "PMPML Pass Centre Hadapsar", "distance": "6 km"},
        {"name": "PMPML Pass Centre Deccan", "distance": "3 km"},
        {"name": "PMPML Pass Centre Pimpri", "distance": "7 km"},
        {"name": "PMPML Pass Centre Wakad", "distance": "6 km"},
        {"name": "PMPML Pass Centre Katraj", "distance": "5 km"},
        {"name": "PMPML Pass Centre Viman Nagar", "distance": "5 km"},
        {"name": "PMPML Pass Centre Aundh", "distance": "4 km"},
      ],
      "Ahmedabad": [
        {"name": "AMTS Pass Centre Lal Darwaja", "distance": "3 km"},
        {"name": "BRTS Pass Centre Naroda", "distance": "5 km"},
        {"name": "AMTS Pass Centre Maninagar", "distance": "4 km"},
        {"name": "AMTS Pass Centre Satellite", "distance": "5 km"},
        {"name": "AMTS Pass Centre Naranpura", "distance": "4 km"},
        {"name": "AMTS Pass Centre Bopal", "distance": "7 km"},
        {"name": "BRTS Pass Centre Nikol", "distance": "6 km"},
        {"name": "AMTS Pass Centre Vastral", "distance": "7 km"},
        {"name": "AMTS Pass Centre Gota", "distance": "5 km"},
        {"name": "AMTS Pass Centre Chandkheda", "distance": "6 km"},
      ],
      "Jaipur": [
        {"name": "RSRTC Pass Centre Sindhi Camp", "distance": "3 km"},
        {"name": "JCTSL Pass Centre Mansarovar", "distance": "5 km"},
        {"name": "RSRTC Pass Centre Narayan Singh Circle", "distance": "4 km"},
        {"name": "JCTSL Pass Centre Vaishali Nagar", "distance": "5 km"},
        {"name": "RSRTC Pass Centre Ajmer Road", "distance": "4 km"},
        {"name": "JCTSL Pass Centre Malviya Nagar", "distance": "5 km"},
        {"name": "RSRTC Pass Centre Tonk Road", "distance": "4 km"},
        {"name": "JCTSL Pass Centre Vidhyadhar Nagar", "distance": "6 km"},
        {"name": "RSRTC Pass Centre Banipark", "distance": "4 km"},
        {"name": "JCTSL Pass Centre Raja Park", "distance": "5 km"},
      ],
      "Coimbatore": [
        {"name": "TNSTC Pass Centre Gandhipuram", "distance": "2 km"},
        {"name": "TNSTC Pass Centre Ukkadam", "distance": "3 km"},
        {"name": "TNSTC Pass Centre RS Puram", "distance": "4 km"},
        {"name": "TNSTC Pass Centre Peelamedu", "distance": "5 km"},
        {"name": "TNSTC Pass Centre Singanallur", "distance": "5 km"},
        {"name": "TNSTC Pass Centre Saibaba Colony", "distance": "4 km"},
        {"name": "TNSTC Pass Centre Ganapathy", "distance": "5 km"},
        {"name": "TNSTC Pass Centre Vadavalli", "distance": "6 km"},
        {"name": "TNSTC Pass Centre Podanur", "distance": "4 km"},
        {"name": "TNSTC Pass Centre Kuniyamuthur", "distance": "5 km"},
      ],
    },
  };

  static List<Map<String, String>> getPlaces(String service, String city) {
    return serviceData[service]?[city] ?? [];
  }
}

// ─────────────────────────────────────────────
// App Root
// ─────────────────────────────────────────────
class SmartQueueApp extends StatelessWidget {
  const SmartQueueApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Queue',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.deepPurple,
          foregroundColor: Colors.white,
        ),
      ),
      home: const SplashScreen(),
    );
  }
}

// ─────────────────────────────────────────────
// Splash Screen
// ─────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => AuthScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.queue, size: 64, color: Colors.deepPurple),
            const SizedBox(height: 16),
            const Text(
              "SmartQueue",
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Skip the wait, not the visit",
              style: TextStyle(fontSize: 14, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Auth Screen
// ─────────────────────────────────────────────
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  _AuthScreenState createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController userController = TextEditingController();
  final TextEditingController passController = TextEditingController();
  String errorMessage = "";

  void login() {
    String user = userController.text.trim();
    String pass = passController.text.trim();
    if (user == "192324123" && pass == "123") {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => HomeScreen()),
      );
    } else {
      setState(() {
        errorMessage = "Wrong User ID or Password ❌";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Login"),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => HomeScreen()),
              );
            },
            child: const Text("Skip", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Login / Sign Up",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: userController,
                decoration: const InputDecoration(
                  labelText: "User ID",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: passController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: "Password",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: login,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                ),
                child: const Text("Continue"),
              ),
              const SizedBox(height: 10),
              Text(errorMessage, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Home Screen
// ─────────────────────────────────────────────
class HomeScreen extends StatelessWidget {
  final List<Map<String, dynamic>> services = const [
    {"name": "Hospital", "icon": Icons.local_hospital},
    {"name": "Temple", "icon": Icons.temple_hindu},
    {"name": "Government Office", "icon": Icons.account_balance},
    {"name": "Restaurant", "icon": Icons.restaurant},
    {"name": "College Office", "icon": Icons.school},
    {"name": "Bus Pass Center", "icon": Icons.directions_bus},
  ];

  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("SmartQueue"),
        centerTitle: true,
        backgroundColor: Colors.deepPurple,
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: services.length,
        itemBuilder: (context, index) {
          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      CityScreen(service: services[index]["name"]),
                ),
              );
            },
            child: Card(
              elevation: 5,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    services[index]["icon"],
                    size: 40,
                    color: Colors.deepPurple,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    services[index]["name"],
                    style: const TextStyle(fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────
// City Screen
// ─────────────────────────────────────────────
class CityScreen extends StatelessWidget {
  final String service;

  const CityScreen({super.key, required this.service});

  final List<String> cities = const [
    "Chennai",
    "Bangalore",
    "Hyderabad",
    "Mumbai",
    "Delhi",
    "Kolkata",
    "Pune",
    "Ahmedabad",
    "Jaipur",
    "Coimbatore",
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Select City – $service")),
      body: ListView.separated(
        itemCount: cities.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          return ListTile(
            leading: const Icon(Icons.location_city, color: Colors.deepPurple),
            title: Text(cities[index]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      NearbyScreen(service: service, city: cities[index]),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Nearby Screen  ← now uses AppData.getPlaces()
// ─────────────────────────────────────────────
class NearbyScreen extends StatelessWidget {
  final String service;
  final String city;

  const NearbyScreen({super.key, required this.service, required this.city});

  @override
  Widget build(BuildContext context) {
    final List<Map<String, String>> places = AppData.getPlaces(service, city);

    return Scaffold(
      appBar: AppBar(title: Text("$service – $city")),
      body: places.isEmpty
          ? const Center(child: Text("No places found for this selection."))
          : ListView.separated(
              itemCount: places.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                return ListTile(
                  leading: const Icon(Icons.place, color: Colors.deepPurple),
                  title: Text(places[index]["name"]!),
                  subtitle: Text("📍 ${places[index]["distance"]}"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => QueueScreen(
                          placeName: places[index]["name"]!,
                          city: city,
                          service: service,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

// ─────────────────────────────────────────────
// Queue Screen
// ─────────────────────────────────────────────
class QueueScreen extends StatefulWidget {
  final String placeName;
  final String city;
  final String service;

  const QueueScreen({
    super.key,
    required this.placeName,
    required this.city,
    required this.service,
  });

  @override
  _QueueScreenState createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  late int currentQueue; // people already in queue
  late int yourToken; // your assigned token
  late int waitingTime; // estimated wait in minutes
  bool joined = false;

  @override
  void initState() {
    super.initState();
    // Simulate live queue data
    currentQueue = Random().nextInt(30) + 5;
    yourToken = 0;
    waitingTime = 0;
  }

  void joinQueue() {
    setState(() {
      joined = true;
      yourToken = currentQueue + 1;
      waitingTime = yourToken * 5; // 5 minutes per person
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.placeName)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Info card
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.placeName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${widget.service}  •  ${widget.city}",
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Live queue status
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: "People in Queue",
                    value: "$currentQueue",
                    icon: Icons.people,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    label: "Avg Wait / Person",
                    value: "5 min",
                    icon: Icons.timer,
                    color: Colors.blue,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            if (!joined) ...[
              Text(
                "Tap below to join the digital queue.\nYou'll get a token number instantly.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: joinQueue,
                icon: const Icon(Icons.queue),
                label: const Text("Join Queue"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ] else ...[
              // Token card
              Card(
                color: Colors.deepPurple,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 24,
                    horizontal: 16,
                  ),
                  child: Column(
                    children: [
                      const Text(
                        "Your Token Number",
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "$yourToken",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 64,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "Estimated Wait: $waitingTime minutes",
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                "✅ You are now in the queue!\nPlease arrive 10 minutes before your turn.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey[700]),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    joined = false;
                    currentQueue = Random().nextInt(30) + 5;
                  });
                },
                icon: const Icon(Icons.cancel_outlined),
                label: const Text("Leave Queue"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Small stat card widget
class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}
