"""
Email Utility for Passport Portal
Sends notifications via Gmail SMTP
"""
import smtplib
import os
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from datetime import datetime

def send_passport_notification(recipient_email, applicant_name, app_id, status, rejection_reason=None):
    """
    Send passport application notification email
    
    Args:
        recipient_email: Email address of the applicant
        applicant_name: Full name of the applicant
        app_id: Application ID
        status: Application status (APPROVED or REJECTED)
        rejection_reason: Reason for rejection (only if status is REJECTED)
    
    Returns:
        tuple: (success: bool, message: str)
    """
    try:
        # Gmail SMTP configuration from environment variables
        smtp_server = os.getenv('SMTP_SERVER', 'smtp.gmail.com')
        smtp_port = int(os.getenv('SMTP_PORT', '587'))
        sender_email = os.getenv('SMTP_EMAIL')
        sender_password = os.getenv('SMTP_PASSWORD')
        
        if not sender_email or not sender_password:
            return False, "Email configuration not set. Please configure SMTP_EMAIL and SMTP_PASSWORD environment variables."
        
        # Create message
        message = MIMEMultipart("alternative")
        message["Subject"] = f"Passport Application #{app_id} - {status}"
        message["From"] = f"Passport Portal <{sender_email}>"
        message["To"] = recipient_email
        
        # Email content based on status
        if status == 'APPROVED':
            html_content = f"""
            <html>
                <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #333;">
                    <div style="max-width: 600px; margin: 0 auto; padding: 20px; border: 1px solid #ddd; border-radius: 10px;">
                        <h2 style="color: #28a745; text-align: center;">
                            🎉 Passport Application Approved!
                        </h2>
                        <p>Dear <strong>{applicant_name}</strong>,</p>
                        <p>We are pleased to inform you that your passport application has been <strong style="color: #28a745;">APPROVED</strong> and archived.</p>
                        
                        <div style="background-color: #f8f9fa; padding: 15px; border-left: 4px solid #28a745; margin: 20px 0;">
                            <p style="margin: 5px 0;"><strong>Application ID:</strong> #{app_id}</p>
                            <p style="margin: 5px 0;"><strong>Status:</strong> Approved & Archived</p>
                            <p style="margin: 5px 0;"><strong>Date:</strong> {datetime.now().strftime('%B %d, %Y')}</p>
                        </div>
                        
                        <p><strong>Next Steps:</strong></p>
                        <ul>
                            <li>Your passport is being processed for issuance</li>
                            <li>You will receive further instructions via email</li>
                            <li>Please keep your Application ID for reference</li>
                        </ul>
                        
                        <p>If you have any questions, please contact our support team.</p>
                        
                        <hr style="border: none; border-top: 1px solid #ddd; margin: 20px 0;">
                        <p style="color: #666; font-size: 12px; text-align: center;">
                            This is an automated message from Passport Portal System.<br>
                            Please do not reply to this email.
                        </p>
                    </div>
                </body>
            </html>
            """
            text_content = f"""
            Passport Application Approved!
            
            Dear {applicant_name},
            
            We are pleased to inform you that your passport application has been APPROVED and archived.
            
            Application ID: #{app_id}
            Status: Approved & Archived
            Date: {datetime.now().strftime('%B %d, %Y')}
            
            Next Steps:
            - Your passport is being processed for issuance
            - You will receive further instructions via email
            - Please keep your Application ID for reference
            
            If you have any questions, please contact our support team.
            
            ---
            This is an automated message from Passport Portal System.
            Please do not reply to this email.
            """
        else:  # REJECTED
            html_content = f"""
            <html>
                <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #333;">
                    <div style="max-width: 600px; margin: 0 auto; padding: 20px; border: 1px solid #ddd; border-radius: 10px;">
                        <h2 style="color: #dc3545; text-align: center;">
                            ❌ Passport Application Update
                        </h2>
                        <p>Dear <strong>{applicant_name}</strong>,</p>
                        <p>We regret to inform you that your passport application has been <strong style="color: #dc3545;">REJECTED</strong> and archived.</p>
                        
                        <div style="background-color: #f8f9fa; padding: 15px; border-left: 4px solid #dc3545; margin: 20px 0;">
                            <p style="margin: 5px 0;"><strong>Application ID:</strong> #{app_id}</p>
                            <p style="margin: 5px 0;"><strong>Status:</strong> Rejected & Archived</p>
                            <p style="margin: 5px 0;"><strong>Date:</strong> {datetime.now().strftime('%B %d, %Y')}</p>
                        </div>
                        
                        <p><strong>What to do next:</strong></p>
                        <ul>
                            <li>Please review your application details carefully</li>
                            <li>You may submit a new application after addressing any issues</li>
                            <li>Contact our support team if you need clarification</li>
                        </ul>
                        
                        <p>We apologize for any inconvenience this may cause.</p>
                        
                        <hr style="border: none; border-top: 1px solid #ddd; margin: 20px 0;">
                        <p style="color: #666; font-size: 12px; text-align: center;">
                            This is an automated message from Passport Portal System.<br>
                            Please do not reply to this email.
                        </p>
                    </div>
                </body>
            </html>
            """
            text_content = f"""
            Passport Application Update
            
            Dear {applicant_name},
            
            We regret to inform you that your passport application has been REJECTED and archived.
            
            Application ID: #{app_id}
            Status: Rejected & Archived
            Date: {datetime.now().strftime('%B %d, %Y')}
            
            What to do next:
            - Please review your application details carefully
            - You may submit a new application after addressing any issues
            - Contact our support team if you need clarification
            
            We apologize for any inconvenience this may cause.
            
            ---
            This is an automated message from Passport Portal System.
            Please do not reply to this email.
            """
        
        # Attach both plain text and HTML versions
        part1 = MIMEText(text_content, "plain")
        part2 = MIMEText(html_content, "html")
        message.attach(part1)
        message.attach(part2)
        
        # Send email via Gmail SMTP
        with smtplib.SMTP(smtp_server, smtp_port) as server:
            server.starttls()  # Secure the connection
            server.login(sender_email, sender_password)
            server.send_message(message)
        
        return True, f"Email sent successfully to {recipient_email}"
        
    except smtplib.SMTPAuthenticationError:
        return False, "Failed to authenticate with Gmail. Please check SMTP_EMAIL and SMTP_PASSWORD."
    except smtplib.SMTPException as e:
        return False, f"SMTP error occurred: {str(e)}"
    except Exception as e:
        return False, f"Failed to send email: {str(e)}"
